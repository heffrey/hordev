#!/usr/bin/env bash
# Stop gate for hordev workers (SubagentStop). A worker that answers with a plan
# or an approval request instead of work, that edited nothing and says so by
# naming nothing it did, or that leaves a stub marker in a file its wave owns, is
# sent back before control returns to the orchestrator.
#
# A worker is an agent whose prompt lists files under OUTPUT. One that was asked
# for an answer, such as a review, is never sent back: the orchestrator sees only
# its last message, and the answer was in the one before.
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

# 3. Agents that never write files.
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

# lists_files <prompt, or - for stdin>: whether its OUTPUT block has bullets, even
# ones the wave gate would refuse.
lists_files() {
  local found
  found=$(dispatch_surfaces "${roots%%$'\n'*}" "$1")
  grep -qE $'^(path\t|bad\t[1-9])' <<< "$found"
}

# asked_for: "files" when the first message of the transcript, or the saved prompt
# it points at, lists files under OUTPUT; "answer" when it does not; nothing when
# that cannot be read.
asked_for() {
  local first prompt name root kind=answer
  first=$(awk '/"type":"user"/ { print; exit }' "$transcript")
  prompt=$(json_field content message <<< "$first")
  [ -n "$prompt" ] || prompt=$(json_field text message <<< "$first")
  [ -n "$prompt" ] || return 0
  if lists_files - <<< "$prompt"; then echo files; return; fi
  while IFS= read -r name; do
    [ -n "$name" ] || continue
    kind=""
    while IFS= read -r root; do
      [ -r "$root/.hordev/dispatch/$name" ] || continue
      if lists_files "$root/.hordev/dispatch/$name"; then echo files; return; fi
      kind=answer
    done <<< "$roots"
  done <<< "$(grep -oE '\.hordev/dispatch/[A-Za-z0-9._-]*[A-Za-z0-9]' <<< "$prompt" | sed 's|.*/||')"
  printf '%s\n' "$kind"
}
asked=""
[ -z "$transcript" ] || asked=$(asked_for)
[ "$asked" != answer ] || exit 0

# 5. A BLOCKED worker, or one that asks the orchestrator for something, may stop.
#    Dispatch prompts name both phrases, so most reports that hold them say
#    "none" or "nothing is BLOCKED". Those still get checked.
asks=$(tr '\n' ' ' <<< "$msg" | sed -E \
  -e 's/([Nn]othing|[Nn]one|[Nn]ot|[Nn]o [a-z]+)( [a-z]+){0,3} BLOCKED/ /g' \
  -e 's/NEEDS FROM ORCHESTRATOR[^A-Za-z0-9]*([Nn]one|[Nn]othing|[Nn]\/[Aa])([^A-Za-z]|$)/ /g')
if grep -qE -e '(^|[^A-Za-z])BLOCKED([^A-Za-z]|$)' \
  -e 'NEEDS FROM ORCHESTRATOR[^A-Za-z0-9]*[A-Za-z0-9]' <<< "$asks"; then
  exit 0
fi

# 6. A message that reports no work is a block in two cases: it uses a stock phrase
#    for a plan or an approval request, or the transcript holds no edit. The second
#    catches most plans, which rarely use the phrases. Words that only describe the
#    plan, or say work is undone or still to come, are taken out before the work
#    check. Reading and verifying come before a plan, so they are not work; "let me
#    know if" closes many a finished report, so it counts only beside a word about
#    going ahead. "No changes needed" is a result.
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
  -e 'let me know (if|when|whether|and)[^.?!]{0,100}(plan|approach|proceed|go ahead|start|begin|implement|continue)' <<< "$norm"; then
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

# idle: it was asked for files and edited none. A file it wrote through Bash does
# not show here; its report does.
idle() {
  [ "$asked" = files ] && ! grep -qE '"id":"[^"]*","name":"(Write|Edit|MultiEdit|NotebookEdit)"' "$transcript"
}

WHOLE="Only your last message reaches the orchestrator, so give your whole report again."
if ! grep -qE \
  -e "(^|[^a-z-])$W([^a-z]|\$)" \
  -e '[0-9]+[[:space:]]*/[[:space:]]*[0-9]+[[:space:]]*(tests?[[:space:]]*)?(pass|passed|passing)' \
  -e '(^|[^0-9])0 (failures|failed|errors)' \
  -e '(tests?|suite|checks?)( [a-z]+){0,2} green' \
  -e 'exit (status |code )?0' \
  -e "(^|[^a-z])no ([a-z]+ )?$C (is |are |was |were )?(needed|required|necessary|made)" \
  -e "made no ([a-z]+ )?$C" \
  -e 'nothing (to|needs?|needed) (to )?(change|changing|edit|editing|fix|fixing|do)([^a-z]|$)' <<< "$rest"; then
  redo="Make the changes in your OUTPUT, run the verification command and report what changed with its raw output. If you cannot, report BLOCKED with the reason. If the work is done or nothing needed changing, say so. $WHOLE"
  [ -n "$is_plan" ] && block "hordev: you returned a plan or asked for approval instead of doing the work. $redo"
  idle && block "hordev: you edited no file, and your report names nothing you did. $redo"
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
