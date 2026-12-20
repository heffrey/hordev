#!/usr/bin/env bash
# hooks/subagent-guard.sh (PreToolUse) against fixture payloads and projects.
set -uo pipefail
. "$(dirname "$0")/lib.sh"
. "$REPO/hooks/lib.sh"

HOOK="$REPO/hooks/subagent-guard.sh"

run_guard() { # run_guard <stdin-json>
  printf '%s' "$1" | bash "$HOOK"
}

# Fixture project with a worktree and saved dispatch prompts.
P=$(scratch)
WT="$P/.claude/worktrees/horde-1"
mkdir -p "$WT/.hordev/dispatch" "$WT/src" "$WT/admin/pages" "$P/src"
cat > "$WT/.hordev/dispatch/task-widget.md" <<'EOF'
TASK: Implement widget

OUTPUT — your entire write surface:
- src/widget.ts
- test/widget.test.ts
- admin/**
Touch nothing else.

VERIFY WITH EXACTLY THIS:
    npm test
EOF
printf 'session -\nprompt task-widget.md\n' > "$WT/.hordev/dispatch/.active"

# 1. Main orchestrator (no agent_id) is never blocked.
out=$(run_guard "{\"cwd\":\"$WT\",\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"git commit -m ok\"}}")
assert_empty "orchestrator git commit allowed" "$out"

out=$(run_guard "{\"cwd\":\"$WT\",\"tool_name\":\"EnterWorktree\",\"tool_input\":{}}")
assert_empty "orchestrator EnterWorktree allowed" "$out"

out=$(run_guard "{\"cwd\":\"$WT\",\"tool_name\":\"Edit\",\"tool_input\":{\"file_path\":\"$WT/src/other.ts\"}}")
assert_empty "orchestrator edit outside OUTPUT allowed" "$out"

# 2. Non-hordev project stays silent even for subagents.
NON=$(scratch)
out=$(run_guard "{\"agent_id\":\"a1\",\"cwd\":\"$NON\",\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"git commit -m ok\"}}")
assert_empty "non-hordev project ignores subagent git" "$out"

# 3. HORDEV_GUARD=off disables guard completely.
out=$(printf '%s' "{\"agent_id\":\"a1\",\"cwd\":\"$WT\",\"tool_name\":\"EnterWorktree\",\"tool_input\":{}}" | HORDEV_GUARD=off bash "$HOOK")
assert_empty "HORDEV_GUARD=off silences EnterWorktree deny" "$out"

# 4. EnterWorktree is denied inside a subagent.
out=$(run_guard "{\"agent_id\":\"a1\",\"cwd\":\"$WT\",\"tool_name\":\"EnterWorktree\",\"tool_input\":{}}")
assert_contains "subagent EnterWorktree denied" "$out" '"permissionDecision":"deny"'
assert_json "EnterWorktree deny is valid JSON" "$out"

# 5. Mutating git commands are denied inside a subagent.
for cmd in \
  "git commit -m hi" \
  "git add -A && npm test" \
  "npm test && git stash" \
  "git -C \"$WT\" reset --hard" \
  "git checkout -b foo" \
  "git push origin main" \
  "git rm src/widget.ts" \
  "git branch -D old" \
  "timeout 60 git push origin main"; do
  out=$(run_guard "{\"agent_id\":\"a1\",\"cwd\":\"$WT\",\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"${cmd//\"/\\\"}\"}}")
  assert_contains "denies mutating git: $cmd" "$out" '"permissionDecision":"deny"'
  assert_json "mutating git deny JSON valid: $cmd" "$out"
done

# 6. Read-only git and quoted git mentions are allowed.
for cmd in \
  "git status" \
  "git diff HEAD" \
  "git log --oneline -5" \
  "git show --stat HEAD" \
  "git branch --list" \
  "git fetch origin" \
  "echo \"never run git commit here\"" \
  "grep 'git stash' README.md" \
  "npm test"; do
  out=$(run_guard "{\"agent_id\":\"a1\",\"cwd\":\"$WT\",\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"${cmd//\"/\\\"}\"}}")
  assert_empty "allows non-mutating bash: $cmd" "$out"
done

# 7. Write-surface enforcement (Edit / Write / NotebookEdit).
out=$(run_guard "{\"agent_id\":\"a1\",\"cwd\":\"$WT\",\"tool_name\":\"Write\",\"tool_input\":{\"file_path\":\"$WT/src/widget.ts\"}}")
assert_empty "allows exact declared OUTPUT file" "$out"

out=$(run_guard "{\"agent_id\":\"a1\",\"cwd\":\"$WT\",\"tool_name\":\"Edit\",\"tool_input\":{\"file_path\":\"admin/pages/index.tsx\"}}")
assert_empty "allows glob-matched declared OUTPUT file" "$out"

out=$(run_guard "{\"agent_id\":\"a1\",\"cwd\":\"$WT\",\"tool_name\":\"Edit\",\"tool_input\":{\"file_path\":\"$WT/src/unrelated.ts\"}}")
assert_contains "denies write outside declared OUTPUT" "$out" '"permissionDecision":"deny"'
assert_contains "names undeclared relative path" "$out" 'src/unrelated.ts'
assert_json "write-surface deny is valid JSON" "$out"

out=$(run_guard "{\"agent_id\":\"a1\",\"cwd\":\"$WT\",\"tool_name\":\"NotebookEdit\",\"tool_input\":{\"notebook_path\":\"$WT/notebooks/extra.ipynb\"}}")
assert_contains "denies NotebookEdit outside declared OUTPUT" "$out" '"permissionDecision":"deny"'

# 8. Main-checkout escape is blocked even if filename matches OUTPUT.
out=$(run_guard "{\"agent_id\":\"a1\",\"cwd\":\"$WT\",\"tool_name\":\"Write\",\"tool_input\":{\"file_path\":\"$P/src/widget.ts\"}}")
assert_contains "denies write escaping worktree to main checkout" "$out" '"permissionDecision":"deny"'
assert_contains "reason mentions main checkout" "$out" 'main checkout'

# 9. Always-allowed destinations (~/.claude/hordev/, /tmp/). .hordev/ is covered by the prompts (HV-154).
out=$(run_guard "{\"agent_id\":\"a1\",\"cwd\":\"$WT\",\"tool_name\":\"Write\",\"tool_input\":{\"file_path\":\"$WT/.hordev/run-log.md\"}}")
assert_contains "denies .hordev/ files no prompt lists" "$out" '"permissionDecision":"deny"'

printf 'OUTPUT:\n- .hordev/run-log.md\n' > "$WT/.hordev/dispatch/task-log.md"
printf 'session -\nprompt task-widget.md\nprompt task-log.md\n' > "$WT/.hordev/dispatch/.active"
out=$(run_guard "{\"agent_id\":\"a1\",\"cwd\":\"$WT\",\"tool_name\":\"Write\",\"tool_input\":{\"file_path\":\"$WT/.hordev/run-log.md\"}}")
assert_empty "allows .hordev/ file once a prompt lists it" "$out"
printf 'session -\nprompt task-widget.md\n' > "$WT/.hordev/dispatch/.active"

HOME_DIR=$(scratch)
out=$(printf '%s' "{\"agent_id\":\"a1\",\"cwd\":\"$WT\",\"tool_name\":\"Edit\",\"tool_input\":{\"file_path\":\"$HOME_DIR/proposed-amendments.md\"}}" | HORDEV_HOME="$HOME_DIR" bash "$HOOK")
assert_empty "allows Reflect writes to HORDEV_HOME" "$out"

out=$(run_guard "{\"agent_id\":\"a1\",\"cwd\":\"$WT\",\"tool_name\":\"Write\",\"tool_input\":{\"file_path\":\"/tmp/hordev-scratch-task1.log\"}}")
assert_empty "allows /tmp scratch writes" "$out"

# 10. Before Cut (no .hordev/dispatch/), normal writes inside project are allowed.
EARLY=$(scratch)
mkdir -p "$EARLY/.hordev"
out=$(run_guard "{\"agent_id\":\"a1\",\"cwd\":\"$EARLY\",\"tool_name\":\"Write\",\"tool_input\":{\"file_path\":\"$EARLY/src/app.ts\"}}")
assert_empty "allows writes when no dispatch directory exists yet" "$out"

# ---------------------------------------------------------------------------
# G1-G25: the guard while a wave is open.
# ---------------------------------------------------------------------------
DENY_PREFIX='{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":"hordev: '
SID=s1

world() {   # P main checkout, WT worktree with a wave open for s1, WT2 a second worktree, OTHER outside P
  P=$(real_path "$(scratch)"); OTHER=$(real_path "$(scratch)")
  WT=$P/.claude/worktrees/one; WT2=$P/.claude/worktrees/two
  mkdir -p "$WT/.hordev/dispatch" "$WT/src/deep" "$WT/admin" "$WT/notebooks" "$WT2/src" "$P/src" "$P/apps/web"
  printf 'TASK: a\nWORKTREE: %s\n\nOUTPUT — your entire write surface:\n- src/a.ts\n- test/a.test.ts — new\n- admin/**\n- notebooks/ok.ipynb\nTouch nothing else.\n' "$WT" > "$WT/.hordev/dispatch/a.md"
  printf 'OUTPUT:\n- src/old.ts\n' > "$WT/.hordev/dispatch/old.md"      # left by an earlier wave; the marker does not list it
  printf 'session s1\nprompt a.md\n' > "$WT/.hordev/dispatch/.active"
}
head_() { printf '{"session_id":"%s","transcript_path":"/t/s.jsonl","cwd":"%s","permission_mode":"default","agent_id":"a1","agent_type":"general-purpose","hook_event_name":"PreToolUse"' "$SID" "$1"; }
head_nosid() { printf '{"transcript_path":"/t/s.jsonl","cwd":"%s","permission_mode":"default","agent_id":"a1","agent_type":"general-purpose","hook_event_name":"PreToolUse"' "$1"; }
pl_bash() {   # pl_bash <cwd> <command>
  printf '%s,"tool_name":"Bash","tool_input":{"command":"%s","description":"d"},"tool_use_id":"toolu_01"}' "$(head_ "$1")" "$(json_escape "$2")"; }
pl_bash_nosid() {
  printf '%s,"tool_name":"Bash","tool_input":{"command":"%s","description":"d"},"tool_use_id":"toolu_01"}' "$(head_nosid "$1")" "$(json_escape "$2")"; }
pl_file() {   # pl_file <Edit|Write|NotebookEdit> <cwd> <path>
  local key=file_path; [ "$1" = NotebookEdit ] && key=notebook_path
  printf '%s,"tool_name":"%s","tool_input":{"%s":"%s","content":"x"},"tool_use_id":"toolu_01"}' "$(head_ "$2")" "$1" "$key" "$(json_escape "$3")"; }
pl_tool() {   # pl_tool <tool name> <cwd>   e.g. EnterWorktree, Read
  printf '%s,"tool_name":"%s","tool_input":{},"tool_use_id":"toolu_01"}' "$(head_ "$2")" "$1"; }
six_payloads() {   # the six payloads of G3, one per line
  pl_bash "$WT" 'git commit -m x'
  pl_bash "$P" 'git commit -m x'
  pl_file Write "$WT" "$WT/src/other.ts"
  pl_file Write "$WT" "$P/src/a.ts"
  pl_file NotebookEdit "$WT" "$WT/notebooks/extra.ipynb"
  pl_tool EnterWorktree "$WT"
}

# From $OTHER, so a wave open in the checkout running the suite cannot reach a unit.
guard() { OUT=$(cd "$OTHER" && printf '%s' "$1" | env -u HORDEV_GUARD -u CLAUDE_PROJECT_DIR bash "$HOOK" 2>&1); ST=$?; }
allow() {     # allow <name> <payload>: exit 0, nothing on stdout or stderr
  guard "$2"; if [ "$ST" = 0 ] && [ -z "$OUT" ]; then pass "$1"; else fail "$1" "exit $ST, output: $OUT"; fi; }
deny() {      # deny <name> <payload> [text the reason must contain]...
  local name=$1 s; guard "$2"; shift 2
  [ "$ST" = 0 ] || { fail "$name" "exit $ST"; return; }
  case "$OUT" in "$DENY_PREFIX"*'"}}') ;; *) fail "$name" "not a denial: $OUT"; return ;; esac
  case "$OUT" in *$'\n'*) fail "$name" "denial spans lines: $OUT"; return ;; esac
  assert_json "$name: valid JSON" "$OUT"
  for s in "$@"; do case "$OUT" in *"$s"*) ;; *) fail "$name" "reason lacks: $s | $OUT"; return ;; esac; done
  pass "$name"
}
run_env() {   # run_env <payload> [VAR=value...]: from OTHER with a clean environment plus the assignments
  local payload=$1; shift
  OUT=$(cd "$OTHER" && printf '%s' "$payload" | env -u HORDEV_GUARD -u CLAUDE_PROJECT_DIR "$@" bash "$HOOK" 2>&1); ST=$?
}

# G1: a main-session call is silent without running any helper.
world
S=$(scratch)
for n in awk sed grep sort tr cut git; do
  printf '#!/bin/sh\n: > "%s/ran"\nexit 99\n' "$S" > "$S/$n"; chmod +x "$S/$n"
done
main_silent() {   # main_silent <name> <payload>
  local out st
  rm -f "$S/ran"
  out=$(printf '%s' "$2" | PATH="$S:$PATH" bash "$HOOK" 2>&1); st=$?
  if [ "$st" = 0 ] && [ -z "$out" ] && [ ! -e "$S/ran" ]; then pass "$1"; else fail "$1" "exit $st, output: $out, helper ran: $([ -e "$S/ran" ] && echo yes || echo no)"; fi
}
main_head() { printf '{"session_id":"%s","transcript_path":"/t/s.jsonl","cwd":"%s","permission_mode":"default","hook_event_name":"PreToolUse"' "$SID" "$WT"; }
main_silent "G1 main-session Bash git commit" "$(main_head),\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"git commit -m x\",\"description\":\"d\"},\"tool_use_id\":\"toolu_01\"}"
main_silent "G1 main-session Bash mentioning agent_id in escaped quotes" "$(main_head),\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"git commit -m \\\"agent_id\\\"\",\"description\":\"d\"},\"tool_use_id\":\"toolu_01\"}"
main_silent "G1 main-session EnterWorktree" "$(main_head),\"tool_name\":\"EnterWorktree\",\"tool_input\":{},\"tool_use_id\":\"toolu_01\"}"
main_silent "G1 main-session Write" "$(main_head),\"tool_name\":\"Write\",\"tool_input\":{\"file_path\":\"$WT/src/other.ts\",\"content\":\"x\"},\"tool_use_id\":\"toolu_01\"}"

# G2: HORDEV_GUARD.
world
p=$(pl_bash "$WT" 'git commit -m x')
run_env "$p" HORDEV_GUARD=off
if [ "$ST" = 0 ] && [ -z "$OUT" ]; then pass "G2 HORDEV_GUARD=off silent"; else fail "G2 HORDEV_GUARD=off silent" "exit $ST: $OUT"; fi
for v in on OFF 0; do
  run_env "$p" "HORDEV_GUARD=$v"
  case "$OUT" in "$DENY_PREFIX"*'"}}') pass "G2 HORDEV_GUARD=$v denies" ;; *) fail "G2 HORDEV_GUARD=$v denies" "$OUT" ;; esac
done
run_env "$p"
case "$OUT" in "$DENY_PREFIX"*'"}}') pass "G2 HORDEV_GUARD unset denies" ;; *) fail "G2 HORDEV_GUARD unset denies" "$OUT" ;; esac
rm -f "$WT/.hordev/dispatch/.active"
run_env "$p" HORDEV_GUARD=on
if [ "$ST" = 0 ] && [ -z "$OUT" ]; then pass "G2 no marker with HORDEV_GUARD=on silent"; else fail "G2 no marker with HORDEV_GUARD=on silent" "exit $ST: $OUT"; fi

# G3: silence without a wave, whatever the dispatch folder holds.
world; rm -f "$WT/.hordev/dispatch/.active"
allow "G3 no wave: Bash git commit in the worktree" "$(pl_bash "$WT" 'git commit -m x')"
allow "G3 no wave: Bash git commit in the main checkout" "$(pl_bash "$P" 'git commit -m x')"
allow "G3 no wave: Write outside prompt" "$(pl_file Write "$WT" "$WT/src/other.ts")"
allow "G3 no wave: Write into main checkout" "$(pl_file Write "$WT" "$P/src/a.ts")"
allow "G3 no wave: NotebookEdit" "$(pl_file NotebookEdit "$WT" "$WT/notebooks/extra.ipynb")"
allow "G3 no wave: EnterWorktree" "$(pl_tool EnterWorktree "$WT")"

# G4: another session's marker is silence.
world
printf 'session s2\nprompt a.md\n' > "$WT/.hordev/dispatch/.active"
SID=s1
i=0
while IFS= read -r p; do i=$((i + 1)); allow "G4 session s1 silent under s2's wave, payload $i" "$p"; done <<< "$(six_payloads)"
SID=s2
i=0
while IFS= read -r p; do i=$((i + 1)); deny "G4 session s2 denied, payload $i" "$p"; done <<< "$(six_payloads)"
SID=s1

# G5: session - matches any session; a payload with no session_id matches only session -.
world
printf 'session -\nprompt a.md\n' > "$WT/.hordev/dispatch/.active"
SID=s7
deny "G5 session - matches s7" "$(pl_bash "$WT" 'git commit -m x')"
deny "G5 session - matches a payload with no session_id" "$(pl_bash_nosid "$WT" 'git commit -m x')"
printf 'session s1\nprompt a.md\n' > "$WT/.hordev/dispatch/.active"
allow "G5 session s1 marker, no session_id: silent" "$(pl_bash_nosid "$WT" 'git commit -m x')"
SID=s1

# G6: a malformed or unreadable marker is silence.
world
m="$WT/.hordev/dispatch/.active"
printf '' > "$m"
allow "G6 empty marker: Bash" "$(pl_bash "$WT" 'git commit -m x')"
allow "G6 empty marker: Write" "$(pl_file Write "$WT" "$WT/src/other.ts")"
printf 'prompt a.md\n' > "$m"
allow "G6 prompt-only marker: Bash" "$(pl_bash "$WT" 'git commit -m x')"
allow "G6 prompt-only marker: Write" "$(pl_file Write "$WT" "$WT/src/other.ts")"
printf 'session\nprompt a.md\n' > "$m"
allow "G6 session-without-id marker: Bash" "$(pl_bash "$WT" 'git commit -m x')"
allow "G6 session-without-id marker: Write" "$(pl_file Write "$WT" "$WT/src/other.ts")"
printf 'garbage\nmore garbage\n' > "$m"
allow "G6 garbage marker: Bash" "$(pl_bash "$WT" 'git commit -m x')"
allow "G6 garbage marker: Write" "$(pl_file Write "$WT" "$WT/src/other.ts")"
printf 'session s1\nprompt a.md\n' > "$m"; chmod 000 "$m"
if [ -r "$m" ]; then
  printf '  skip  G6 unreadable marker (running as root)\n'
else
  allow "G6 unreadable marker: Bash" "$(pl_bash "$WT" 'git commit -m x')"
fi
chmod 644 "$m"

# G7: no lib.sh, empty or broken input.
world
T=$(scratch); cp "$HOOK" "$T/subagent-guard.sh"
out=$(printf '%s' "$(pl_bash "$WT" 'git commit -m x')" | bash "$T/subagent-guard.sh" 2>&1); st=$?
if [ "$st" = 0 ] && [ -z "$out" ]; then pass "G7 no lib.sh: silent, exit 0"; else fail "G7 no lib.sh: silent, exit 0" "exit $st: $out"; fi
g7() { # g7 <name> <stdin text>
  local out st
  out=$(printf '%s' "$2" | bash "$HOOK" 2>&1); st=$?
  if [ "$st" = 0 ] && [ -z "$out" ]; then pass "$1"; else fail "$1" "exit $st: $out"; fi
}
g7 "G7 empty stdin" ""
g7 "G7 newline-only stdin" "$(printf '\n')"
g7 "G7 not json" "not json"
g7 "G7 truncated payload" '{"agent_id":"a1","tool_name":"Bash","tool_input":{"command":"git comm'
g7 "G7 agent_id and no tool_name" '{"agent_id":"a1","cwd":"'"$WT"'"}'
g7 "G7 Bash with empty tool_input" "$(head_ "$WT"),\"tool_name\":\"Bash\",\"tool_input\":{},\"tool_use_id\":\"toolu_01\"}"
g7 "G7 Write with no file path" "$(head_ "$WT"),\"tool_name\":\"Write\",\"tool_input\":{\"content\":\"x\"},\"tool_use_id\":\"toolu_01\"}"

# G8: other tools are silent.
world
allow "G8 Read silent" "$(pl_tool Read "$WT")"
allow "G8 Grep silent" "$(pl_tool Grep "$WT")"
allow "G8 Task silent" "$(pl_tool Task "$P")"

# G9: EnterWorktree.
world
deny "G9 EnterWorktree in the worktree" "$(pl_tool EnterWorktree "$WT")" EnterWorktree 'NEEDS FROM ORCHESTRATOR'
deny "G9 EnterWorktree in the main checkout" "$(pl_tool EnterWorktree "$P")" EnterWorktree 'NEEDS FROM ORCHESTRATOR'
deny "G9 EnterWorktree below the main checkout" "$(pl_tool EnterWorktree "$P/apps/web")" EnterWorktree 'NEEDS FROM ORCHESTRATOR'
allow "G9 EnterWorktree with no wave in the directory" "$(pl_tool EnterWorktree "$OTHER")"

# G10: denied Bash commands (tests/fixtures/guard-denied.tsv, 194 rows).
world
n=0
while IFS= read -r line; do
  case "$line" in *$'\t'*) ;; *) continue ;; esac   # comment lines hold no tab
  sub=${line%%$'\t'*}
  cmd=${line#*$'\t'}
  cmd=${cmd%%$'\t'*}
  cmd=${cmd//⏎/$'\n'}
  cmd=${cmd//⇥/$'\t'}
  n=$((n + 1))
  deny "G10 denied: ${cmd//$'\n'/⏎}" "$(pl_bash "$WT" "$cmd")" "git $sub" 'NEEDS FROM ORCHESTRATOR'
done < "$REPO/tests/fixtures/guard-denied.tsv"
if [ "$n" = 194 ]; then pass "G10 ran all 194 denied rows"; else fail "G10 ran all 194 denied rows" "ran $n"; fi

# G11: allowed Bash commands (tests/fixtures/guard-allowed.tsv, 194 rows).
world
n=0
while IFS= read -r line; do
  case "$line" in *$'\t'*) ;; *) continue ;; esac   # comment lines hold no tab
  cmd=${line%%$'\t'*}
  cmd=${cmd//⏎/$'\n'}
  cmd=${cmd//⇥/$'\t'}
  n=$((n + 1))
  allow "G11 allowed: ${cmd//$'\n'/⏎}" "$(pl_bash "$WT" "$cmd")"
done < "$REPO/tests/fixtures/guard-allowed.tsv"
if [ "$n" = 194 ]; then pass "G11 ran all 194 allowed rows"; else fail "G11 ran all 194 allowed rows" "ran $n"; fi

# G12: write roots, every session directory against every target.
world; SID=s1
allow "G12 P: covered target" "$(pl_file Write "$P" "$WT/src/a.ts")"
allow "G12 WT: covered target" "$(pl_file Write "$WT" "$WT/src/a.ts")"
allow "G12 P/apps/web: covered target" "$(pl_file Write "$P/apps/web" "$WT/src/a.ts")"
deny "G12 P: uncovered target in wave" "$(pl_file Write "$P" "$WT/src/other.ts")" 'src/other.ts' 'NEEDS FROM ORCHESTRATOR'
deny "G12 WT: uncovered target in wave" "$(pl_file Write "$WT" "$WT/src/other.ts")" 'src/other.ts' 'NEEDS FROM ORCHESTRATOR'
deny "G12 P/apps/web: uncovered target in wave" "$(pl_file Write "$P/apps/web" "$WT/src/other.ts")" 'src/other.ts' 'NEEDS FROM ORCHESTRATOR'
deny "G12 P: main checkout target" "$(pl_file Write "$P" "$P/src/a.ts")" "$P/src/a.ts" 'main checkout' "$WT"
deny "G12 WT: main checkout target" "$(pl_file Write "$WT" "$P/src/a.ts")" "$P/src/a.ts" 'main checkout' "$WT"
deny "G12 P/apps/web: main checkout target" "$(pl_file Write "$P/apps/web" "$P/src/a.ts")" "$P/src/a.ts" 'main checkout' "$WT"
deny "G12 P: another worktree target" "$(pl_file Write "$P" "$WT2/src/a.ts")" "$WT2/src/a.ts" 'another worktree' "$WT"
deny "G12 WT: another worktree target" "$(pl_file Write "$WT" "$WT2/src/a.ts")" "$WT2/src/a.ts" 'another worktree' "$WT"
deny "G12 P/apps/web: another worktree target" "$(pl_file Write "$P/apps/web" "$WT2/src/a.ts")" "$WT2/src/a.ts" 'another worktree' "$WT"
allow "G12 P: temp directory target" "$(pl_file Write "$P" "$OTHER/scratch.log")"
allow "G12 WT: temp directory target" "$(pl_file Write "$WT" "$OTHER/scratch.log")"
allow "G12 P/apps/web: temp directory target" "$(pl_file Write "$P/apps/web" "$OTHER/scratch.log")"

# G13: Edit and NotebookEdit follow the same roots.
world
allow "G13 Edit covered" "$(pl_file Edit "$P" "$WT/src/a.ts")"
deny "G13 Edit uncovered" "$(pl_file Edit "$P" "$WT/src/other.ts")" 'src/other.ts'
deny "G13 Edit main checkout" "$(pl_file Edit "$WT" "$P/src/a.ts")" 'main checkout' "$WT"
allow "G13 NotebookEdit covered" "$(pl_file NotebookEdit "$WT" "$WT/notebooks/ok.ipynb")"
deny "G13 NotebookEdit uncovered" "$(pl_file NotebookEdit "$WT" "$WT/notebooks/extra.ipynb")" 'notebooks/extra.ipynb'
deny "G13 NotebookEdit main checkout" "$(pl_file NotebookEdit "$WT" "$P/nb.ipynb")" 'main checkout' "$WT"
allow "G13 Write under admin/** glob" "$(pl_file Write "$WT" "$WT/admin/pages/index.tsx")"
deny "G13 Write .hordev/run-log.md is denied" "$(pl_file Write "$WT" "$WT/.hordev/run-log.md")" '.hordev/run-log.md'
deny "G13 Write its own prompt is denied" "$(pl_file Write "$WT" "$WT/.hordev/dispatch/a.md")" '.hordev/dispatch/a.md'

# G14: relative paths resolve against the session's cwd.
world
allow "G14 relative covered path" "$(pl_file Write "$WT" src/a.ts)"
deny "G14 relative uncovered path" "$(pl_file Write "$WT" src/other.ts)" 'src/other.ts'
allow "G14 relative ../ from a subdirectory" "$(pl_file Write "$WT/src/deep" ../a.ts)"
deny "G14 relative path resolving to main checkout" "$(pl_file Write "$P" src/a.ts)" 'main checkout' "$WT"
allow "G14 relative path climbing into the worktree" "$(pl_file Write "$P/apps/web" ../../.claude/worktrees/one/src/a.ts)"

# G15: symlinks are resolved before the roots are compared.
world
L=$(real_path "$(scratch)")
ln -s "$P" "$L/alias"
ln -s "$P/src" "$WT/admin/escape"
ln -s "$WT/src" "$L/into-src"
allow "G15 alias of the main checkout reaches the worktree" "$(pl_file Write "$L/alias/.claude/worktrees/one" "$L/alias/.claude/worktrees/one/src/a.ts")"
deny "G15 alias, uncovered target" "$(pl_file Write "$L/alias/.claude/worktrees/one" "$L/alias/.claude/worktrees/one/src/other.ts")" 'src/other.ts'
deny "G15 alias of the main checkout is the main checkout" "$(pl_file Write "$L/alias" "$L/alias/src/a.ts")" 'main checkout' "$WT"
deny "G15 admin glob through a symlink into main checkout" "$(pl_file Write "$WT" "$WT/admin/escape/x.ts")" 'main checkout' "$WT"
allow "G15 symlink into the worktree found from the target" "$(pl_file Write "$OTHER" "$L/into-src/a.ts")"
deny "G15 symlink into the worktree, uncovered" "$(pl_file Write "$OTHER" "$L/into-src/other.ts")" 'src/other.ts'

# G16: the wave is found from the target first.
world
mkdir -p "$WT2/.hordev/dispatch"
printf 'OUTPUT:\n- src/b.ts\n' > "$WT2/.hordev/dispatch/b.md"
printf 'session s1\nprompt b.md\n' > "$WT2/.hordev/dispatch/.active"
allow "G16 target covered by the second wave" "$(pl_file Write "$WT" "$WT2/src/b.ts")"
deny "G16 first wave does not cover the target's wave" "$(pl_file Write "$WT" "$WT2/src/a.ts")" 'src/a.ts'
allow "G16 first wave covers its own target" "$(pl_file Write "$WT" "$WT/src/a.ts")"
allow "G16 main checkout session, target in second wave" "$(pl_file Write "$P" "$WT2/src/b.ts")"

# G17: a worktree with another session's wave is just another worktree.
world
mkdir -p "$WT2/.hordev/dispatch"
printf 'OUTPUT:\n- src/x.ts\n' > "$WT2/.hordev/dispatch/x.md"
printf 'session s9\nprompt x.md\n' > "$WT2/.hordev/dispatch/.active"
deny "G17 other session's worktree is another worktree" "$(pl_file Write "$WT" "$WT2/src/x.ts")" 'another worktree' "$WT"

# G18: a wave opened in the main checkout itself.
world
P2=$(real_path "$(scratch)")
mkdir -p "$P2/.hordev/dispatch" "$P2/src"
printf 'TASK: a\nWORKTREE: %s\n\nOUTPUT — your entire write surface:\n- src/a.ts\nTouch nothing else.\n' "$P2" > "$P2/.hordev/dispatch/a.md"
printf 'session s1\nprompt a.md\n' > "$P2/.hordev/dispatch/.active"
allow "G18 main-checkout wave: covered" "$(pl_file Write "$P2" "$P2/src/a.ts")"
deny "G18 main-checkout wave: uncovered" "$(pl_file Write "$P2" "$P2/src/other.ts")" 'src/other.ts'
allow "G18 main-checkout wave: temp directory" "$(pl_file Write "$P2" "$OTHER/x.log")"
deny "G18 main-checkout wave: git commit" "$(pl_bash "$P2" 'git commit -m x')" 'git commit'

# G19: Bash by session directory.
world
for d in "$P" "$WT" "$WT/src/deep" "$P/apps/web"; do
  deny "G19 git commit from $d" "$(pl_bash "$d" 'git commit -m x')" 'git commit'
done
allow "G19 no wave from OTHER" "$(pl_bash "$OTHER" 'git commit -m x')"
allow "G19 git status in the worktree" "$(pl_bash "$WT" 'git status')"

# G20: only the marker's prompts count.
world
deny "G20 prompt not in marker" "$(pl_file Write "$WT" "$WT/src/old.ts")" 'src/old.ts'
printf 'session s1\nprompt a.md\nprompt old.md\n' > "$WT/.hordev/dispatch/.active"
allow "G20 prompt listed in marker" "$(pl_file Write "$WT" "$WT/src/old.ts")"
printf 'OUTPUT:\n- src/b.ts\n' > "$WT/.hordev/dispatch/b.md"
printf 'session s1\nprompt a.md\nprompt b.md\n' > "$WT/.hordev/dispatch/.active"
allow "G20 union: a.md's file" "$(pl_file Write "$WT" "$WT/src/a.ts")"
allow "G20 union: b.md's file" "$(pl_file Write "$WT" "$WT/src/b.ts")"

# G21: a Write whose content quotes a file_path of its own.
world
p="$(head_ "$WT")"',"tool_name":"Write","tool_input":{"content":"x \"file_path\": \"'"$WT"'/src/a.ts\"","file_path":"'"$WT"'/src/other.ts"},"tool_use_id":"toolu_01"}'
deny "G21 real file_path decides, not the one quoted in content" "$p" 'src/other.ts'

# G22: a Bash command with escaped quotes and newlines.
world
p=$(pl_bash "$WT" "$(printf 'echo "a"\nls\ngit commit -m "x y"')")
deny "G22 multi-line command denied on its git line" "$p" 'git commit'
if [ "$(printf '%s' "$OUT" | wc -l | tr -d ' ')" = 0 ]; then pass "G22 denial is one line"; else fail "G22 denial is one line" "$OUT"; fi
cmd2="printf 'echo \"a\"
ls
git status'"
allow "G22 multi-line command without git writes" "$(pl_bash "$WT" "$cmd2")"

# G23: no cwd in the payload.
world
pnc=$(printf '{"session_id":"%s","transcript_path":"/t/s.jsonl","permission_mode":"default","agent_id":"a1","agent_type":"general-purpose","hook_event_name":"PreToolUse","tool_name":"Bash","tool_input":{"command":"git commit -m x","description":"d"},"tool_use_id":"toolu_01"}' "$SID")
OUT=$(cd "$WT" && printf '%s' "$pnc" | env -u CLAUDE_PROJECT_DIR bash "$HOOK" 2>&1); ST=$?
case "$OUT" in "$DENY_PREFIX"*'"}}') pass "G23 no cwd: PWD in the worktree denies" ;; *) fail "G23 no cwd: PWD in the worktree denies" "$OUT" ;; esac
OUT=$(cd "$OTHER" && printf '%s' "$pnc" | env CLAUDE_PROJECT_DIR="$P" bash "$HOOK" 2>&1); ST=$?
case "$OUT" in "$DENY_PREFIX"*'"}}') pass "G23 no cwd: CLAUDE_PROJECT_DIR denies" ;; *) fail "G23 no cwd: CLAUDE_PROJECT_DIR denies" "$OUT" ;; esac
OUT=$(cd "$OTHER" && printf '%s' "$pnc" | env -u CLAUDE_PROJECT_DIR bash "$HOOK" 2>&1); ST=$?
if [ "$ST" = 0 ] && [ -z "$OUT" ]; then pass "G23 no cwd, no project dir, from OTHER: silent"; else fail "G23 no cwd, no project dir, from OTHER: silent" "$OUT"; fi

# G24: long input is decided in time.
world
D24=$(scratch)
mk_long_bash() {   # mk_long_bash <file> <tail>: a Bash payload whose command is a 2,000-line heredoc
  local f=$1 tail=$2 i
  {
    printf '%s,"tool_name":"Bash","tool_input":{"command":"cat > notes.md <<'"'"'EOF'"'"'\\n' "$(head_ "$WT")"
    for ((i = 1; i <= 2000; i++)); do printf 'line %d says \\"git commit\\" and nothing else\\n' "$i"; done
    printf '%s","description":"d"},"tool_use_id":"toolu_01"}' "$tail"
  } > "$f"
}
mk_long_bash "$D24/a.json" 'EOF'
mk_long_bash "$D24/b.json" 'EOF\ngit push origin main'
{
  printf '%s,"tool_name":"Write","tool_input":{"content":"' "$(head_ "$WT")"
  for ((i = 1; i <= 4000; i++)); do printf 'export const value%d = compute(%d, \\"x\\", [1, 2, 3]);\\n' "$i" "$i"; done
  printf '","file_path":"%s"},"tool_use_id":"toolu_01"}' "$WT/src/other.ts"
} > "$D24/c.json"

run_timed() {   # run_timed <seconds> <payload file>: sets OUT and ST; returns 1 when still running at the deadline
  local secs=$1 pf=$2 n=0 d
  d=$(scratch)
  ( cd "$OTHER" && env -u HORDEV_GUARD -u CLAUDE_PROJECT_DIR bash "$HOOK" < "$pf" > "$d/out" 2>&1; echo $? > "$d/st" ) &
  while [ ! -s "$d/st" ]; do
    if [ "$n" -ge "$secs" ]; then kill $! 2>/dev/null; return 1; fi
    sleep 1; n=$((n + 1))
  done
  OUT=$(cat "$d/out"); ST=$(cat "$d/st")
  return 0
}
time_check() {   # time_check <name> <payload file> <silent|deny> [text the reason must contain]
  local name=$1 f=$2 want=$3 try ok=0
  for try in 1 2 3; do
    if run_timed 2 "$f"; then ok=1; break; fi
  done
  if [ "$ok" != 1 ]; then fail "$name runs within 2 seconds" "still running at the deadline"; return; fi
  pass "$name runs within 2 seconds"
  if [ "$want" = silent ]; then
    if [ "$ST" = 0 ] && [ -z "$OUT" ]; then pass "$name is silent"; else fail "$name is silent" "exit $ST: $OUT"; fi
  else
    case "$OUT" in
      *'"permissionDecision":"deny"'*"$4"*) pass "$name is denied naming $4" ;;
      *) fail "$name is denied naming $4" "exit $ST: $OUT" ;;
    esac
  fi
}
time_check "G24(a) 95 KB heredoc command" "$D24/a.json" silent
time_check "G24(b) heredoc then git push" "$D24/b.json" deny 'git push'
time_check "G24(c) 175 KB Write content before file_path" "$D24/c.json" deny 'src/other.ts'

# G25: a worktree kept outside .claude/worktrees/.
P=$(real_path "$(scratch)"); OTHER=$(real_path "$(scratch)"); WT=$OTHER/wt
mkdir -p "$P/.git/worktrees/wt" "$P/src" "$P/.claude/worktrees/two/src" "$WT/src" "$WT/.hordev/dispatch"
printf 'gitdir: %s/.git/worktrees/wt\n' "$P" > "$WT/.git"
printf '%s/.git\n' "$WT" > "$P/.git/worktrees/wt/gitdir"
printf 'OUTPUT:\n- src/a.ts\n' > "$WT/.hordev/dispatch/a.md"
printf 'session s1\nprompt a.md\n' > "$WT/.hordev/dispatch/.active"
allow "G25 covered target in external worktree" "$(pl_file Write "$P" "$WT/src/a.ts")"
deny "G25 uncovered target in external worktree" "$(pl_file Write "$P" "$WT/src/other.ts")" 'src/other.ts'
deny "G25 main checkout from external worktree" "$(pl_file Write "$WT" "$P/src/a.ts")" 'main checkout' "$WT"
deny "G25 registered worktree from external worktree" "$(pl_file Write "$WT" "$P/.claude/worktrees/two/src/a.ts")" 'another worktree' "$WT"
allow "G25 outside the project" "$(pl_file Write "$WT" "$OTHER/notes.txt")"
deny "G25 git commit from main checkout" "$(pl_bash "$P" 'git commit -m x')" 'git commit'
deny "G25 git commit from external worktree" "$(pl_bash "$WT" 'git commit -m x')" 'git commit'
rm -f "$WT/.hordev/dispatch/.active"
mkdir -p "$P/.claude/worktrees/two/.hordev/dispatch"
printf 'OUTPUT:\n- src/a.ts\n' > "$P/.claude/worktrees/two/.hordev/dispatch/a.md"
printf 'session s1\nprompt a.md\n' > "$P/.claude/worktrees/two/.hordev/dispatch/.active"
deny "G25 swapped: external worktree with no wave is another worktree" "$(pl_file Write "$P" "$WT/src/a.ts")" 'another worktree'

# G26: two candidates of a race, their worktrees inside the horde's as
# isolating-horde-workspaces creates them, one wave open in each.
P=$(real_path "$(scratch)"); OTHER=$(real_path "$(scratch)"); WT=$P/.claude/worktrees/horde
mkdir -p "$P/.git/worktrees" "$WT/src"
for w in a b; do
  C=$WT/.worktrees/agent-$w
  mkdir -p "$P/.git/worktrees/agent-$w" "$C/src" "$C/.hordev/dispatch"
  printf 'gitdir: %s/.git/worktrees/agent-%s\n' "$P" "$w" > "$C/.git"
  printf '%s/.git\n' "$C" > "$P/.git/worktrees/agent-$w/gitdir"
  printf 'OUTPUT:\n- src/%s.ts\n' "$w" > "$C/.hordev/dispatch/$w.md"
  printf 'session s1\nprompt %s.md\n' "$w" > "$C/.hordev/dispatch/.active"
done
for at in "$P" "$WT"; do
  allow "G26 from ${at##*/}: a candidate writes its file" "$(pl_file Write "$at" "$WT/.worktrees/agent-a/src/a.ts")"
  deny "G26 from ${at##*/}: not one outside its OUTPUT" "$(pl_file Write "$at" "$WT/.worktrees/agent-a/src/b.ts")" 'src/b.ts'
  deny "G26 from ${at##*/}: not the horde's tree around it" "$(pl_file Write "$at" "$WT/src/a.ts")" 'another worktree'
  deny "G26 from ${at##*/}: no commit" "$(pl_bash "$at" 'git commit -m x')" 'git commit'
done

finish
