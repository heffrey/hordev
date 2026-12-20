#!/usr/bin/env bash
# Stop gate for hordev workers (SubagentStop). Sent back before control returns to
# the orchestrator:
#   - a worker that edited no file and ran nothing but commands that read. It did no
#     work, whatever its message says.
#   - a worker whose message is a plan or an approval request and names no work.
#   - a worker that left a stub marker in a file its wave owns.
# One that is BLOCKED, or that needs something from the orchestrator, may stop.
#
# A worker is an agent whose prompt lists files under OUTPUT. One that was asked
# for an answer, such as a review, is never sent back: the orchestrator sees only
# its last message, and the answer was in the one before.
#
# In auto mode an agent reports by calling SubagentHandback. This hook runs inside
# that call, with the report as the last message, and a block refuses the report.
#
# It acts only while a wave is open for this session (the marker is described in
# lib.sh) and blocks an agent once: the stop after a block always goes through.
# HORDEV_GUARD=off disables it. Depends on bash 3.2 and POSIX tools only.
set -uo pipefail
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib.sh" 2>/dev/null || exit 0
export LC_ALL=C

[ "${HORDEV_GUARD:-auto}" = "off" ] && exit 0

input=$(cat 2>/dev/null || true)
[ -n "$input" ] || exit 0

# 2. The value is a bare boolean, which json_field cannot read: match the text.
case "$input" in
  *'"stop_hook_active":true'* | *'"stop_hook_active": true'*) exit 0 ;;
esac

field() { printf '%s\n' "$input" | json_field "$1"; }

block() {
  printf '{"decision":"block","reason":"%s"}\n' "$(json_escape "$1")"
  exit 0
}

# 3. Agents that never write files. An empty type is one of Claude Code's own, such as
#    the one that suggests the user's next message.
case "$input" in *'"agent_type":""'*) exit 0 ;; esac
case "$(field agent_type)" in
  Explore | Plan | claude-code-guide | statusline-setup) exit 0 ;;
esac

# 4. The session's cwd is the main checkout or a worktree; the wave may be in
#    either. An absent session_id matches only a marker that says "session -".
cwd=$(field cwd)
[ -n "$cwd" ] || cwd="${CLAUDE_PROJECT_DIR:-$PWD}"
session=$(field session_id)
[ -n "$session" ] || session=-
roots=$(wave_roots "$(real_path "$cwd")" "$session")
[ -n "$roots" ] || exit 0

msg=$(field last_assistant_message)
[ -n "$msg" ] || exit 0

# transcript: this agent's own, when the payload names one that can be read.
transcript=$(field agent_transcript_path)
case "$transcript" in '~/'*) transcript=$HOME/${transcript#??} ;; esac
[ -r "$transcript" ] || transcript=""

# lists_files <prompt, or - for stdin>: whether a bullet of its OUTPUT block gives a
# path, even in a form that the wave gate would refuse. One that opens with prose, or
# with file:line, describes an answer.
lists_files() {
  dispatch_surfaces "${roots%%$'\n'*}" "$1" | awk -F'\t' '
    $1 == "path" { found = 1 }
    $1 == "bad" && $2 > 0 && (i = index($3, ": ")) {
      w = substr($3, i + 2)
      sub(/^OUTPUT[^A-Za-z0-9]*/, "", w); sub(/^["`*\047]+/, "", w); sub(/[[:space:],;"`\047].*/, "", w)
      if (w !~ /:./ && w ~ /[^\/]\/$|[.][A-Za-z][A-Za-z0-9]*$|[*]/) found = 1
    }
    END { exit !found }'
}

# what_it_did: "edit" when the transcript holds a call to an editing tool; "read" when
# every call in it only reads; "ran" for anything else, such as a test run or a tool
# this hook does not know. Git counts as reading, since the guard stops the rest.
what_it_did() {
  awk '
    # reads: whether a shell command can only read. When unsure, no.
    function reads(c,    q, i, j, k, n, s, part, w, name) {
      if (c == "" || length(c) > 4000 || index(c, "<<")) return 0
      while (match(c, /[\\"\047]/)) {   # quoted text is an argument
        q = substr(c, RSTART, 1)
        s = s substr(c, 1, RSTART - 1) "x"
        c = substr(c, RSTART + 1)
        if (q == "\\") { c = substr(c, 2); continue }
        if (q == "\047") i = index(c, q)
        else i = match(c, /^([^"\\]|\\.)*"/) ? RLENGTH : 0
        if (!i || (q == "\"" && substr(c, 1, i) ~ /\$\(|`/)) return 0
        c = substr(c, i + 1)
      }
      s = s c
      gsub(/(^|[[:space:]])#[^\n]*/, " ", s)
      gsub(/[0-9]*>&[0-9-]|[0-9&]*>>?[[:space:]]*\/dev\/null|<[[:space:]]*[^[:space:];|&()<>]+/, " ", s)
      if (index(s, ">")) return 0
      gsub(/\$\(|[()`;|&]/, "\n", s)
      n = split(s, part, "\n")
      for (i = 1; i <= n; i++) {
        if (part[i] ~ /[[:space:]]--version([[:space:]]|$)/) continue
        k = split(part[i], w, /[[:space:]]+/)
        for (j = 1; j <= k; j++)
          if (w[j] !~ /^$|^[A-Za-z_][A-Za-z0-9_]*=|^[<!{}]|^(if|then|elif|else|fi|while|until|do|done|time|command)$/) break
        if (j > k || w[j] == "for") continue
        if (w[j] == "xargs") { while (++j <= k && w[j] ~ /^$|^-|^[0-9]+$|^[{][}]$/); if (j > k) continue }
        name = w[j]; sub(/.*\//, "", name)
        if (!index(commands, " " name " ")) return 0
        for (j++; j <= k; j++) {
          if (name ~ /^(sed|yq)$/ && w[j] ~ /^-[A-Za-z]*i|^--in-?place/) return 0
          if (name == "sort" && w[j] ~ /^-[A-Za-z]*o|^--output/) return 0
          if (name == "find" && w[j] ~ /^-(delete|ok|okdir|fls|fprint)/) return 0
          if (name == "find" && w[j] ~ /^-exec/ && !index(commands, " " w[j + 1] " ")) return 0
        }
      }
      return 1
    }
    # command: the value of "command" in a call, unescaped.
    function command(s,    out, c) {
      if (!match(s, /^[^"]*"input":[{][^}]*"command":"/)) return ""
      s = substr(s, RLENGTH + 1)
      while (match(s, /["\\]/)) {
        out = out substr(s, 1, RSTART - 1)
        if (substr(s, RSTART, 1) == "\"") return out
        c = substr(s, RSTART + 1, 1)
        out = out (c == "n" ? "\n" : c == "t" ? "\t" : c)
        s = substr(s, RSTART + 2)
      }
      return ""
    }
    BEGIN {
      tools = " Read Grep Glob LS NotebookRead WebFetch WebSearch ToolSearch Skill TodoWrite TaskCreate TaskGet TaskList TaskUpdate TaskOutput TaskStop BashOutput KillShell SendMessage SubagentHandback AskUserQuestion EnterPlanMode ExitPlanMode "
      commands = " [ [[ ag awk basename cat cd cmp column comm cut date df diff dirname du echo egrep exit export expr false fd fgrep file find git grep head hostname id jq less ls md5 md5sum more nl od paste printf ps pwd read readlink realpath rev rg sed seq set sha256sum shasum sleep sort stat strings tac tail test tr tree true type uname uniq unset wc which whoami xxd yq "
    }
    edit { next }
    index($0, "\"type\":\"tool_use\"") {
      s = $0
      while (match(s, /"type":"tool_use","id":"[^"]*","name":"[^"]*"/)) {
        name = substr(s, RSTART, RLENGTH); s = substr(s, RSTART + RLENGTH)
        sub(/"$/, "", name); sub(/.*"/, "", name)
        if (name ~ /^(Write|Edit|MultiEdit|NotebookEdit)$/) { edit = 1; next }
        if (name == "Bash" ? !reads(command(s)) : !index(tools, " " name " ")) ran = 1
      }
    }
    END { print edit ? "edit" : ran ? "ran" : "read" }
  ' "$transcript"
}

# asked_for: "files" when the first message of the transcript, or the first saved
# prompt it points at, lists files under OUTPUT; "answer" when it does not; nothing
# when that cannot be read. A message with TASK and WORKTREE lines is a prompt itself,
# and any saved prompt it names is another agent's.
asked_for() {
  local first prompt name root kind=answer
  first=$(awk '/"type":"user"/ { print; exit }' "$transcript")
  prompt=$(json_field content message <<< "$first")
  [ -n "$prompt" ] || prompt=$(json_field text message <<< "$first")
  [ -n "$prompt" ] || return 0
  if lists_files - <<< "$prompt"; then echo files; return; fi
  case $'\n'"$prompt" in *$'\nTASK'*$'\nWORKTREE'*) echo answer; return ;; esac
  while IFS= read -r name; do
    [ -n "$name" ] || continue
    kind=""
    while IFS= read -r root; do
      [ -r "$root/.hordev/dispatch/$name" ] || continue
      if lists_files "$root/.hordev/dispatch/$name"; then echo files; else echo answer; fi
      return
    done <<< "$roots"
  done <<< "$(grep -oE '\.hordev/dispatch/[A-Za-z0-9._-]*[A-Za-z0-9]' <<< "$prompt" | sed 's|.*/||')"
  printf '%s\n' "$kind"
}
asked=""
[ -z "$transcript" ] || asked=$(asked_for)
[ "$asked" != answer ] || exit 0

# 5. A worker that says it is BLOCKED, or that it needs something from the
#    orchestrator, may stop. The prompt holds both phrases, so plans and finished
#    reports repeat them ("if a check fails I will report BLOCKED"). What counts is a
#    line or sentence that opens with one, after marks and a label such as "Status:",
#    or one that says something is BLOCKED with no if, not or would in it.
said=$(awk '{ gsub(/[.?!;][[:space:]]+/, "&\n"); print }' <<< "$msg" | sed -E \
  -e 's/^[^A-Za-z0-9]+//' \
  -e 's/^([Ss]tatus|STATUS|[Rr]esult|RESULT|[Tt]ask [A-Za-z0-9._-]+)[^A-Za-z0-9]+//')
needs=$(sed -n '/^NEEDS FROM ORCHESTRATOR/,$p' <<< "$said" | tr '\n' ' ' |
  sed -E 's/^NEEDS FROM ORCHESTRATOR[^A-Za-z0-9]*//')
case "$needs" in [Nn]one* | [Nn]othing* | [Nn]o\ * | [Nn]/[Aa]*) needs="" ;; esac
[ -z "$needs" ] || exit 0
blocked=$(grep -E "^BLOCKED([^A-Za-z]|\$)|(^|[^A-Za-z])([Ii]s|[Aa]re|[Aa]m|[Rr]eporting( (this|it))?( as)?) BLOCKED([^A-Za-z]|\$)|'[ms] (reporting )?BLOCKED([^A-Za-z]|\$)" <<< "$said" |
  grep -vE "(^|[^A-Za-z])([Ii]f|[Uu]nless|[Ww]hen|[Ww]hether|[Oo]therwise|[Ww]ould|[Nn]othing|[Nn]one|[Nn]ot|[Nn]o [a-z]+)([^A-Za-z]|\$).*BLOCKED|^BLOCKED (if|when|unless)|^BLOCKED[^A-Za-z0-9]*([Nn]one|[Nn]othing|[Nn]o|[Nn]/[Aa])[^A-Za-z0-9]*\$")
[ -z "$blocked" ] || exit 0

# 6. A message that reports no work. After a worker that edited or ran something, only
#    the words can tell: words that merely describe the plan, or say work is undone or
#    still to come, are taken out first. Reading and verifying come before a plan, so
#    they are not work; "let me know if" closes many a finished report, so it counts
#    only beside a word about going ahead. "No changes needed" is a result.
CURLY=$'\xe2\x80\x99'
norm=$(printf '%s' "$msg" | sed "s/$CURLY/'/g" | tr 'A-Z' 'a-z')
is_plan=""
if grep -qE -e '(^|[^a-z])(here is|here'"'"'s|here are|below is|this is)[[:space:]]+(the|a|my|our)[[:space:]]+([a-z-]+[[:space:]]+){0,3}plan([^a-z]|$)' \
  -e 'would you like me to' \
  -e '(shall|should) i (proceed|go ahead|implement|start|begin|continue)' \
  -e 'do you want me to' \
  -e '(ready|waiting|awaiting|await)( for)?( your)? (approval|sign-?off|go-?ahead|confirmation)' \
  -e '^[[:space:]]*#*[[:space:]]*([a-z-]+[[:space:]]+){0,2}plan:?[[:space:]]*$' \
  -e '(^|[^a-z])ready to (implement|proceed|start|begin)([^a-z]|$)' \
  -e 'please (confirm|approve)([^a-z]|$)' \
  -e 'let me know (if|when|whether|and)[^.?!]{0,100}(plan|approach|proceed|go ahead|start|begin|implement)' <<< "$norm"; then
  is_plan=1
fi

W='(implemented|wrote|written|rewrote|rewritten|created|added|updated|modified|changed|replaced|extended|fixed|refactored|renamed|moved|removed|deleted|converted|generated|regenerated|formatted|reformatted|ran|passed|passing|passes|built|done|finished|completed)'
C='(changes?|modifications?|edits?)'
rest=$(sed -E \
  -e "s/(no|nothing)( [a-z]+){0,4} (yet|so far|until|before)/ /g" \
  -e "s/(to be|will be|would be|should be|must be|can be|not|n't|never|nothing|no files?|no code)( [a-z]+){0,2} $W/ /g" \
  -e "s/(once|when|after|until|before)( [a-z'-]+){0,6} $W/ /g" \
  -e 's/(is|are|being|gets?)( [a-z]+){0,1} (replaced|moved|changed|modified|extended|updated|added|removed|deleted|renamed|rewritten|generated)/ /g' \
  -e "s/$W( up)?( [a-z-]+){0,4} (plan|proposal|outline|design|approach|breakdown)/ /g" \
  -e "s/(plan|proposal|outline|design|approach|breakdown)( [a-z-]+){0,3} $W/ /g" <<< "$norm")

did=""
[ "$asked" != files ] || did=$(what_it_did)

# An agent that only read did no work, whatever words its message holds: a plan quotes
# "as written" and "files changed" from its prompt.
WORK=(-e "(^|[^a-z-])$W([^a-z]|\$)"
  -e '[0-9]+[[:space:]]*/[[:space:]]*[0-9]+[[:space:]]*(tests?[[:space:]]*)?(pass|passed|passing)'
  -e '(^|[^0-9])0 (failures|failed|errors)'
  -e '(tests?|suite|checks?)( [a-z]+){0,2} green'
  -e 'exit (status |code )?0'
  -e "made no ([a-z]+ )?$C" -e "(^|[^a-z])no ([a-z]+ )?$C (were |was )?made")
[ "$did" != read ] || WORK=()
WHOLE="Only your last message reaches the orchestrator, so give your whole report again."
if ! grep -qE ${WORK[@]+"${WORK[@]}"} \
  -e "(^|[^a-z])no ([a-z]+ )?$C (is |are |was |were )?(needed|required|necessary)" \
  -e 'nothing (to|needs?|needed) (to )?(change|changing|edit|editing|fix|fixing|do)([^a-z]|$)' <<< "$rest"; then
  redo="Make the changes in your OUTPUT, run the verification command and report what changed with its raw output. If you cannot, start your report with BLOCKED and the reason. If the work is done or nothing needed changing, say so. $WHOLE"
  [ -z "$is_plan" ] || block "hordev: you returned a plan or asked for approval instead of doing the work. $redo"
  case "$did" in
    read) block "hordev: you edited no file and ran nothing but commands that read. $redo" ;;
    ran) block "hordev: you edited no file, and your report names nothing you did. $redo" ;;
  esac
fi

# 7. A path the message names counts when a wave root owns it and it is a
#    readable file. Scan each once for stub markers, keeping the first three.

# named_paths <root>: whatever in the message could be a path under <root>,
# relative to it, each once. The text is cut twice, because brackets and
# parentheses are part of a route folder (app/[id]/page.tsx) and also what a
# sentence puts around a path.
named_paths() {
  {
    grep -oE '[A-Za-z0-9_./@+-]+' <<< "$msg"
    sed 's/](/ /g' <<< "$msg" | grep -oE '[][(){}$A-Za-z0-9_./@+-]+' | sed -E 's/^[[(]+//; s/[]).]+$//'
  } | ROOT="$1/" awk '
    { sub(/\.+$/, ""); sub(/^(\.\/)+/, "") }
    index($0, ENVIRON["ROOT"]) == 1 { $0 = substr($0, length(ENVIRON["ROOT"]) + 1) }
    $0 == "" || /^\// || ("/" $0 "/") ~ /\/\.\.\// { next }
    !seen[$0]++
  '
}

STUB='NotImplementedError|FIXME|TODO:[[:space:]]*(implement|fill|finish)|TODO[[:space:]]+(implement|fill|finish)([^A-Za-z]|$)'
STUB="$STUB"'|(#|//)[[:space:]]*stub([^A-Za-z]|$)|throw new Error\([^)]*[Nn]ot [Ii]mplemented'
STUB="$STUB"'|(todo|unimplemented)!\(|(panic|fatalError)\([^)]*([Nn]ot [Ii]mplemented|[Uu]nimplemented|TODO)'
stubs=""
while IFS= read -r root; do
  surfaces=$(wave_surfaces "$root")
  while IFS= read -r rel; do
    [ -f "$root/$rel" ] && [ -r "$root/$rel" ] || continue
    path_matches_surfaces "$rel" <<< "$surfaces" || continue
    while IFS= read -r n; do
      [ -n "$n" ] && stubs="$stubs${stubs:+; }$rel:$n"
    done <<< "$(grep -InE "$STUB" -- "$root/$rel" 2>/dev/null | head -n 3 | cut -d: -f1)"
  done <<< "$(named_paths "$root")"
done <<< "$roots"

if [ -n "$stubs" ]; then
  block "hordev: unfinished stub markers in files you own: $stubs. Finish them and re-run the verification command. If a marker belongs there, such as one in a test fixture, say so. $WHOLE"
fi

exit 0
