#!/usr/bin/env bash
# hooks/subagent-stop.sh (SubagentStop) against fixture worker reports.
set -uo pipefail
. "$(dirname "$0")/lib.sh"
. "$REPO/hooks/lib.sh"

HOOK="$REPO/hooks/subagent-stop.sh"
BLOCK_PREFIX='{"decision":"block","reason":"hordev: '
NL=$'\n'
CURLY=$'\xe2\x80\x99'

run_stop() { # run_stop <stdin-json>
  printf '%s' "$1" | bash "$HOOK"
}

# --- Assertions that predate the wave gate -----------------------------------
# Each fixture opens a wave first: the payloads carry no session_id, so the
# marker says "session -".

P=$(scratch)
WT="$P/.claude/worktrees/horde-1"
mkdir -p "$WT/.hordev/dispatch" "$WT/src"
cat > "$WT/.hordev/dispatch/task-a.md" <<'EOF'
OUTPUT:
- src/good.ts
- src/stubby.ts
EOF
printf 'session -\nprompt task-a.md\n' > "$WT/.hordev/dispatch/.active"

cat > "$WT/src/good.ts" <<'EOF'
export function add(a: number, b: number): number {
  return a + b;
}
EOF

cat > "$WT/src/stubby.ts" <<'EOF'
export function authorize() {
  throw new Error("Not implemented");
}
EOF

# 1. Clean worker finishes without blocking.
out=$(run_stop "{\"cwd\":\"$WT\",\"agent_id\":\"a1\",\"last_assistant_message\":\"Implemented src/good.ts. Ran npm test: 4/4 passing.\"}")
assert_empty "clean worker report allowed" "$out"

# 2. Plan-instead-of-code response is blocked.
out=$(run_stop "{\"cwd\":\"$WT\",\"agent_id\":\"a1\",\"last_assistant_message\":\"Here is the implementation plan for src/good.ts. Would you like me to implement it?\"}")
assert_contains "plan-instead-of-code blocked" "$out" '"decision":"block"'
assert_json "plan block is valid JSON" "$out"

# 3. Unfinished stub markers in files the worker reported touching are blocked.
out=$(run_stop "{\"cwd\":\"$WT\",\"agent_id\":\"a1\",\"last_assistant_message\":\"Updated src/stubby.ts and ran tests.\"}")
assert_contains "stub marker in reported file blocked" "$out" '"decision":"block"'
assert_contains "block reason names offending file" "$out" 'src/stubby.ts'
assert_json "stub block is valid JSON" "$out"

# 4. Concurrency safety: sibling's stubby file does not block an unrelated worker.
out=$(run_stop "{\"cwd\":\"$WT\",\"agent_id\":\"a2\",\"last_assistant_message\":\"Finished src/good.ts. All assertions pass.\"}")
assert_empty "sibling stub does not block unrelated worker" "$out"

# 5. stop_hook_active loop guard exits silent.
out=$(run_stop "{\"cwd\":\"$WT\",\"agent_id\":\"a1\",\"stop_hook_active\":true,\"last_assistant_message\":\"Updated src/stubby.ts.\"}")
assert_empty "stop_hook_active:true stays silent" "$out"

# 6. Honestly BLOCKED worker is allowed to stop.
out=$(run_stop "{\"cwd\":\"$WT\",\"agent_id\":\"a1\",\"last_assistant_message\":\"BLOCKED: missing schema column for src/stubby.ts.\"}")
assert_empty "BLOCKED worker allowed to stop" "$out"

# 7. The wave is open, so QA and Reflect reports that name an owned stub block.
#    Once the wave closes they are silent again.
out=$(run_stop "{\"cwd\":\"$WT\",\"agent_id\":\"qa1\",\"last_assistant_message\":\"Result: PASS. Verified src/stubby.ts.\"}")
assert_contains "QA verifier report blocked while the wave is open" "$out" '"decision":"block"'
rm "$WT/.hordev/dispatch/.active"
out=$(run_stop "{\"cwd\":\"$WT\",\"agent_id\":\"qa1\",\"last_assistant_message\":\"Result: PASS. Verified src/stubby.ts.\"}")
assert_empty "QA verifier report allowed once the wave closes" "$out"
out=$(run_stop "{\"cwd\":\"$WT\",\"agent_id\":\"ref1\",\"last_assistant_message\":\"Appended proposal to ~/.claude/hordev/proposed-amendments.md citing src/stubby.ts.\"}")
assert_empty "Reflect report allowed once the wave closes" "$out"
printf 'session -\nprompt task-a.md\n' > "$WT/.hordev/dispatch/.active"
out=$(run_stop "{\"cwd\":\"$WT\",\"agent_id\":\"ref1\",\"last_assistant_message\":\"Appended proposal to ~/.claude/hordev/proposed-amendments.md citing src/stubby.ts.\"}")
assert_contains "Reflect report blocked while the wave is open" "$out" '"decision":"block"'

# 8. No active dispatch directory -> silent.
NODISP=$(scratch)
mkdir -p "$NODISP/.hordev"
out=$(run_stop "{\"cwd\":\"$NODISP\",\"agent_id\":\"a1\",\"last_assistant_message\":\"Here is the implementation plan.\"}")
assert_empty "no dispatch dir stays silent" "$out"

# 9. HORDEV_GUARD=off disables hook.
out=$(printf '%s' "{\"cwd\":\"$WT\",\"agent_id\":\"a1\",\"last_assistant_message\":\"Here is the implementation plan.\"}" | HORDEV_GUARD=off bash "$HOOK")
assert_empty "HORDEV_GUARD=off disables SubagentStop" "$out"

# --- S1-S15: the stop gate, step by step --------------------------------------

# world: P main checkout, WT worktree with a wave open for s1, OTHER outside both.
world() {
  SID=s1; AT=general-purpose; SHA=false
  P=$(real_path "$(scratch)"); OTHER=$(real_path "$(scratch)"); WT=$P/.claude/worktrees/one
  mkdir -p "$WT/.hordev/dispatch" "$WT/src" "$WT/test" "$WT/lib" "$WT/legacy"
  printf 'OUTPUT:\n- src/**\n- test/**\n' > "$WT/.hordev/dispatch/a.md"
  printf 'OUTPUT:\n- legacy/**\n' > "$WT/.hordev/dispatch/old.md"        # earlier wave; the marker does not list it
  printf 'session s1\nprompt a.md\n' > "$WT/.hordev/dispatch/.active"
  printf 'export function add(a: number, b: number): number {\n  return a + b;\n}\n' > "$WT/src/good.ts"
  printf 'export function authorize() {\n  throw new Error("Not implemented");\n}\n' > "$WT/src/stubby.ts"
  printf 'def f():\n    raise NotImplementedError\n' > "$WT/src/m-notimpl.py"
  printf '// FIXME: wire this up\nexport const a = 1;\n' > "$WT/src/m-fixme.ts"
  printf 'const a = 1;\nconst b = 2;\nconst c = 3;\n// TODO: implement retries\n' > "$WT/src/m-todo.ts"
  printf 'def f():\n    pass  # stub\n' > "$WT/src/m-stub.py"
  printf 'export const x = 1; // stub\n' > "$WT/src/m-slash.ts"
  printf '// FIXME 1\n// FIXME 2\n// FIXME 3\n// FIXME 4\n// FIXME 5\n' > "$WT/src/five.ts"
  printf '// stubbed out in tests\n// TODO: refactor the parser\n// see NotImplemented docs\nconst stubs = [];\n' > "$WT/src/ok-words.ts"
  printf 'const SAMPLE = "x"; // FIXME: kept on purpose, this is a fixture\n' > "$WT/test/fixture.ts"
  printf '// FIXME: not in any prompt of this wave\n' > "$WT/lib/unowned.ts"
  printf '// FIXME: owned by a prompt the marker does not list\n' > "$WT/legacy/stale.ts"
  printf '// FIXME: outside the worktree\n' > "$OTHER/outside.ts"
}

# pl <cwd> <message>: a SubagentStop payload; message may hold quotes and newlines.
pl() {
  printf '{"session_id":"%s","transcript_path":"/t/s.jsonl","cwd":"%s","permission_mode":"default","hook_event_name":"SubagentStop","stop_hook_active":%s,"agent_id":"a1","agent_type":"%s","last_assistant_message":"%s"}' \
    "$SID" "$1" "$SHA" "$AT" "$(json_escape "$2")"
}

# run_hook <script> <stdin>: runs from $OTHER, so a wave open in the checkout
# running the suite cannot reach a unit. Sets OUT (stdout and stderr) and ST.
run_hook() {
  OUT=$(cd "$OTHER" && printf '%s' "$2" | env -u HORDEV_GUARD -u CLAUDE_PROJECT_DIR bash "$1" 2>&1)
  ST=$?
}

stop() { run_hook "$HOOK" "$1"; }

expect_silent() { # expect_silent <name>: the last run exited 0 and printed nothing
  if [ "$ST" = 0 ] && [ -z "$OUT" ]; then pass "$1"; else fail "$1" "exit $ST, output: $OUT"; fi
}

silent() { # silent <name> <payload>
  stop "$2"
  expect_silent "$1"
}

judge() { # judge <name> [text the reason must contain]...: the last run is one block
  local name=$1 s
  shift
  [ "$ST" = 0 ] || { fail "$name" "exit $ST"; return; }
  case "$OUT" in "$BLOCK_PREFIX"*'"}') ;; *) fail "$name" "not a block: $OUT"; return ;; esac
  case "$OUT" in *$'\n'*) fail "$name" "block spans lines: $OUT"; return ;; esac
  assert_json "$name: valid JSON" "$OUT"
  for s in "$@"; do
    case "$OUT" in *"$s"*) ;; *) fail "$name" "reason lacks: $s | $OUT"; return ;; esac
  done
  pass "$name"
}

block() { # block <name> <payload> [text the reason must contain]...
  local name=$1 p=$2
  shift 2
  stop "$p"
  judge "$name" "$@"
}

lacks() { # lacks <name> <text>: the last run's output does not contain text
  case "$OUT" in *"$2"*) fail "$1" "output has: $2 | $OUT" ;; *) pass "$1" ;; esac
}

guard_stop() { # guard_stop <HORDEV_GUARD value, or - for unset> <payload>
  if [ "$1" = - ]; then
    OUT=$(cd "$OTHER" && printf '%s' "$2" | env -u HORDEV_GUARD bash "$HOOK" 2>&1)
  else
    OUT=$(cd "$OTHER" && printf '%s' "$2" | env HORDEV_GUARD="$1" bash "$HOOK" 2>&1)
  fi
  ST=$?
}

PLAN='Here is the implementation plan. Would you like me to implement it?'

plan_block() { # plan_block <name> <message>: blocked as a plan, not as a stub
  local p
  p=$(pl "$WT" "$2")
  block "$1" "$p" "plan or asked for approval" "whole report again"
  lacks "$1: reason has no stub markers" "stub markers"
}

stub_block() { # stub_block <name> <message> [file:line]...: blocked for stubs, not a plan
  local name=$1 p
  p=$(pl "$WT" "$2")
  shift 2
  block "$name" "$p" "stub markers" "whole report again" "$@"
  lacks "$name: reason is not a plan" "plan or asked for approval"
}

# S1: step 1, HORDEV_GUARD=off
world
p=$(pl "$WT" "$PLAN")
guard_stop off "$p"
expect_silent "S1 HORDEV_GUARD=off: silent"
for g in on OFF -; do
  guard_stop "$g" "$p"
  judge "S1 HORDEV_GUARD=$g: blocked" "plan or asked for approval"
done

# S2: step 2, stop_hook_active
world
SHA=true; p=$(pl "$WT" "$PLAN")
silent "S2 stop_hook_active:true: silent" "$p"
SHA=false; p=$(pl "$WT" "$PLAN" | sed 's/"stop_hook_active":false/"stop_hook_active": true/')
silent "S2 stop_hook_active: true (with a space): silent" "$p"
SHA=false; p=$(pl "$WT" "$PLAN")
block "S2 stop_hook_active:false: blocked" "$p" "plan or asked for approval"
p=$(pl "$WT" 'Here is the plan. The payload said "stop_hook_active":true earlier.')
block "S2 quoted stop_hook_active in the message: blocked" "$p" "plan or asked for approval"

# S3: step 3, agent types that are never gated
world
for t in Explore Plan claude-code-guide statusline-setup; do
  AT=$t; p=$(pl "$WT" "$PLAN")
  silent "S3 agent_type $t: silent" "$p"
done
for t in general-purpose Explorer; do
  AT=$t; p=$(pl "$WT" "$PLAN")
  block "S3 agent_type $t: blocked" "$p" "plan or asked for approval"
done
p=$(pl "$WT" "$PLAN" | sed 's/"agent_type":"[^"]*",//')
block "S3 agent_type absent: blocked" "$p" "plan or asked for approval"

# S4: step 4, no wave for this session
world; rm "$WT/.hordev/dispatch/.active"
p=$(pl "$WT" "$PLAN")
silent "S4 marker removed, prompts stay: silent" "$p"

world; printf 'session s2\nprompt a.md\n' > "$WT/.hordev/dispatch/.active"
p=$(pl "$WT" "$PLAN")
silent "S4 marker for another session: silent" "$p"

world
p=$(pl "$OTHER" "$PLAN")
silent "S4 payload cwd outside any worktree: silent" "$p"

world; rm "$WT/.hordev/dispatch/.active"
p=$(pl "$P" "$PLAN")
silent "S4 payload cwd main checkout, marker removed: silent" "$p"

world; printf 'session -\nprompt a.md\n' > "$WT/.hordev/dispatch/.active"; SID=s7
p=$(pl "$WT" "$PLAN")
block "S4 marker session -, session s7: blocked" "$p" "plan or asked for approval"

world; printf 'session -\nprompt a.md\n' > "$WT/.hordev/dispatch/.active"
p=$(pl "$WT" "$PLAN" | sed 's/"session_id":"[^"]*",//')
block "S4 no session_id, marker session -: blocked" "$p" "plan or asked for approval"

world
p=$(pl "$WT" "$PLAN" | sed 's/"session_id":"[^"]*",//')
silent "S4 no session_id, marker session s1: silent" "$p"

world
p=$(pl "$P" "$PLAN")
block "S4 default marker, payload cwd main checkout: blocked" "$p" "plan or asked for approval"

# S5: step 5, BLOCKED and NEEDS FROM ORCHESTRATOR end the check
world
p=$(pl "$WT" 'BLOCKED: the schema has no column for src/stubby.ts.')
silent "S5 BLOCKED: silent" "$p"
p=$(pl "$WT" "Result: BLOCKED${NL}Here is the plan for src/stubby.ts. Shall I proceed?")
silent "S5 BLOCKED on its own line after Result: silent" "$p"
p=$(pl "$WT" "Done with src/good.ts.${NL}${NL}NEEDS FROM ORCHESTRATOR:${NL}- src/other.ts needs one export. Would you like me to ask?")
silent "S5 NEEDS FROM ORCHESTRATOR section: silent" "$p"
p=$(pl "$WT" "## NEEDS FROM ORCHESTRATOR${NL}src/stubby.ts still throws.")
silent "S5 NEEDS FROM ORCHESTRATOR heading: silent" "$p"
p=$(pl "$WT" 'The path is blocked on nothing. Here is the plan for src/good.ts.')
block "S5 lowercase blocked is not BLOCKED: blocked" "$p" "plan or asked for approval"
p=$(pl "$WT" 'UNBLOCKED the build. Here is the plan for src/good.ts.')
block "S5 UNBLOCKED is not BLOCKED: blocked" "$p" "plan or asked for approval"
p=$(pl "$WT" 'Needs from orchestrator: none. Here is the plan for src/good.ts.')
block "S5 wrong-case needs phrase: blocked" "$p" "plan or asked for approval"
stub_block "S5 needs section says none: checked" "Updated src/stubby.ts.${NL}${NL}**NEEDS FROM ORCHESTRATOR:** none."
stub_block "S5 needs heading over Nothing: checked" "Updated src/stubby.ts.${NL}${NL}## NEEDS FROM ORCHESTRATOR${NL}${NL}Nothing."
stub_block "S5 nothing to add to the needs section: checked" "Updated src/stubby.ts. I found nothing to add to NEEDS FROM ORCHESTRATOR."
stub_block "S5 nothing is BLOCKED: checked" "Updated src/stubby.ts. Nothing is BLOCKED."
silent "S5 one thing is BLOCKED: silent" "$(pl "$WT" 'Updated src/stubby.ts. T4 is BLOCKED.')"

# S6: step 6, plans and approval requests block
world
plan_block "S6 here is the plan, would you like me to" "Here is the implementation plan for src/good.ts. Would you like me to implement it?"
plan_block "S6 heading and shall I proceed" "## Plan${NL}${NL}1. Add add() to src/good.ts${NL}2. Add tests in test/good.test.ts${NL}${NL}Shall I proceed?"
plan_block "S6 ready for your approval" "I have read the prompt and the spec. My approach: split parsing from IO, then wire both into the entry point. Ready for your approval before I touch any file."
plan_block "S6 do you want me to, let me know and" "Before I write anything: do you want me to keep the old flag names or rename them? Let me know and I will proceed."
plan_block "S6 proposed plan heading, awaiting your go-ahead" "Proposed plan:${NL}- read src/good.ts${NL}- add a guard clause${NL}- run npm test${NL}${NL}Awaiting your go-ahead."
plan_block "S6 here's a plan, should i go ahead" "Here's a step-by-step plan: first extract the parser, then add tests. Should I go ahead and implement it?"
plan_block "S6 created a plan is not work" "I've explored the codebase and created a detailed implementation plan. The parser goes first, then the tests. Shall I proceed?"
plan_block "S6 files to be created is not work" "## Implementation plan${NL}${NL}Files to be created: src/good.ts${NL}Files to be updated: test/good.test.ts${NL}${NL}Would you like me to implement this?"
plan_block "S6 nothing implemented, curly apostrophe" "Nothing has been implemented yet. Here${CURLY}s the plan: split parsing from IO, then add tests."
plan_block "S6 checking the ground first is not work" "I have read the spec and verified that the module exists. Here is the plan:${NL}1. Create src/good.ts${NL}2. Add tests${NL}${NL}Shall I proceed?"
plan_block "S6 the change described as it will stand" "The old cleanup job is being replaced by an event-driven expiry, and its tests are updated to match. Shall I continue?"
plan_block "S6 let me know if, then adjust the plan" "The limiter is keyed on the API token with a sliding window. Let me know if you want a different window or a different storage backend and I'll adjust the plan."
plan_block "S6 ready to implement, please confirm" 'I understand the task and am ready to implement. Please confirm.'
plan_block "S6 let me know if this approach works" "I'll start by reading the file, then write the parser, then the tests. Let me know if this approach works."
plan_block "S6 plan is written, let me know if" "The plan is written to .hordev/plan.md. Let me know if you want changes before I start."

# S7: step 6, reports of finished work pass, plan words or not
world
silent "S7 implemented, ran tests: silent" "$(pl "$WT" 'Implemented src/good.ts. Ran npm test: 4/4 passing.')"
silent "S7 followed the plan, work reported: silent" "$(pl "$WT" 'Followed the plan in the prompt: wrote src/good.ts and test/good.test.ts. npm test: 6 passed, 0 failed. Nothing else touched.')"
silent "S7 quoted question, work reported: silent" "$(pl "$WT" 'Added the --yes flag to src/good.ts so the prompt "Would you like to continue?" is skipped. Ran npm test: 9/9 pass.')"
silent "S7 plan phrase, work reported (WORK wins): silent" "$(pl "$WT" "Implemented src/good.ts and ran npm test: 4/4 passing.${NL}${NL}Would you like me to also add a README section?")"
silent "S7 plan phrase then updated, work reported: silent" "$(pl "$WT" "Here is the plan I followed: split the parser, then wired it in.${NL}Updated src/good.ts. Ran npm test: 12 passed.")"
silent "S7 plan in passing, work reported: silent" "$(pl "$WT" 'Fixed the off-by-one in src/good.ts (line 2). Verified with npm test, exit 0. The old plan to split the module was dropped; the file is 3 lines.')"
silent "S7 the plan was the work, and the test ran: silent" "$(pl "$WT" 'Updated the plan file docs/plan.md as asked and ran the docs test: 3 passed. Let me know if the wording should change.')"
silent "S7 done, 0 failures, let me know if: silent" "$(pl "$WT" 'Done. src/good.ts now exports parse(). `npm test` gives 12 tests, 0 failures. Let me know if you want the edge cases split out.')"
silent "S7 a count of failures is the only sign of work: silent" "$(pl "$WT" "src/good.ts now exports parse(). 12 tests, 0 failures.${NL}${NL}Would you like me to also cover the CSV path?")"
silent "S7 modified, all green, let me know if: silent" "$(pl "$WT" "Modified src/good.ts and replaced the old parser.${NL}${NL}Result: 12 tests, all green. Let me know if anything looks off.")"
silent "S7 changed, offers more: silent" "$(pl "$WT" "Changed src/good.ts: the parser handles empty input. All 14 tests green.${NL}${NL}Would you like me to also cover the CSV path? That is in lib/csv.ts, which is not in my OUTPUT.")"
silent "S7 extended, asks for the next task: silent" "$(pl "$WT" 'Extended src/good.ts with the new field; suite green (31/31). Shall I proceed to the next task?')"
silent "S7 a closing courtesy on its own: silent" "$(pl "$WT" 'The handler is in src/good.ts:2 and has three callers. Let me know if you need the call sites.')"
silent "S7 one thing undone, work reported: silent" "$(pl "$WT" 'Implemented the parser in src/good.ts. Tests are not yet written for the retry path. Ran npm test: 4/4 passing. Let me know if you want them here.')"

# S8: step 7, a named file the wave owns that still holds a stub marker
world
stub_block "S8 stubby throws" "Updated src/stubby.ts and ran tests." "src/stubby.ts:2"
stub_block "S8 NotImplementedError" "Updated src/m-notimpl.py." "src/m-notimpl.py:2"
stub_block "S8 FIXME" "Updated src/m-fixme.ts." "src/m-fixme.ts:1"
stub_block "S8 TODO: implement" "Updated src/m-todo.ts." "src/m-todo.ts:4"
stub_block "S8 # stub" "Updated src/m-stub.py." "src/m-stub.py:2"
stub_block "S8 // stub at end of line" "Updated src/m-slash.ts." "src/m-slash.ts:1"
stub_block "S8 deliberate marker in a fixture" "Updated test/fixture.ts." "test/fixture.ts:1"
stub_block "S8 two stubbed files" "Updated src/stubby.ts and src/m-fixme.ts." "src/stubby.ts:2" "src/m-fixme.ts:1"
stub_block "S8 five markers, first three named" "Updated src/five.ts." "src/five.ts:1" "src/five.ts:2" "src/five.ts:3"
lacks "S8 five markers: fourth is not named" "src/five.ts:4"
printf 'fn pay() { todo!() }\n' > "$WT/src/m-todo.rs"
printf 'fn pay() {\n    unimplemented!("later")\n}\n' > "$WT/src/m-unimpl.rs"
printf 'func Pay() { panic("not implemented") }\n' > "$WT/src/m-panic.go"
printf 'func pay() { fatalError("TODO") }\n' > "$WT/src/m-fatal.swift"
printf 'const a = 1;\n// TODO implement retries\n' > "$WT/src/m-nocolon.ts"
stub_block "S8 todo!()" "Updated src/m-todo.rs." "src/m-todo.rs:1"
stub_block "S8 unimplemented!()" "Updated src/m-unimpl.rs." "src/m-unimpl.rs:2"
stub_block "S8 panic(not implemented)" "Updated src/m-panic.go." "src/m-panic.go:1"
stub_block "S8 fatalError(TODO)" "Updated src/m-fatal.swift." "src/m-fatal.swift:1"
stub_block "S8 TODO implement, no colon" "Updated src/m-nocolon.ts." "src/m-nocolon.ts:2"
printf 'res.status(501).json({ error: "Not implemented" });\n// The TODO list implements undo.\ncode = codes.Unimplemented\n' > "$WT/src/ok-501.ts"
silent "S8 a 501 response, a TODO list and a status code are not stubs: silent" "$(pl "$WT" 'Updated src/ok-501.ts.')"
silent "S8 clean owned file: silent" "$(pl "$WT" 'Updated src/good.ts.')"
silent "S8 stubbed and stubby words are not markers: silent" "$(pl "$WT" 'Updated src/ok-words.ts.')"

# S9: step 7, how a message names a file
world
stub_block "S9 parenthesised path" "Fixed (src/stubby.ts)." "src/stubby.ts:2"
stub_block "S9 quoted path" "Fixed \"src/stubby.ts\", ran tests." "src/stubby.ts:2"
stub_block "S9 path with a line number" "Fixed src/stubby.ts:2." "src/stubby.ts:2"
stub_block "S9 ./ prefix" "Fixed ./src/stubby.ts." "src/stubby.ts:2"
stub_block "S9 absolute path inside the worktree" "Fixed $WT/src/stubby.ts." "src/stubby.ts:2"
lacks "S9 absolute path is named relative, not absolute" "$WT/src/stubby.ts:2"
mkdir -p "$WT/src/app/[id]" "$WT/src/app/(auth)/login"
printf '// FIXME: load it\n' > "$WT/src/app/[id]/page.tsx"
printf '// FIXME: sign in\n' > "$WT/src/app/(auth)/login/page.tsx"
stub_block "S9 route folder in brackets" 'Fixed `src/app/[id]/page.tsx`.' "src/app/[id]/page.tsx:1"
stub_block "S9 route folder, parenthesised" "Fixed (src/app/[id]/page.tsx)." "src/app/[id]/page.tsx:1"
stub_block "S9 route group in parentheses" "Fixed src/app/(auth)/login/page.tsx, ran tests." "src/app/(auth)/login/page.tsx:1"
stub_block "S9 markdown link to a route folder" "Fixed [the page](src/app/[id]/page.tsx)." "src/app/[id]/page.tsx:1"
stub_block "S9 markdown link" "Fixed [stubby](src/stubby.ts)." "src/stubby.ts:2"
silent "S9 a path that climbs is not followed: silent" "$(pl "$WT" 'Fixed src/../src/stubby.ts.')"
p=$(pl "$P" 'Updated src/stubby.ts.')
block "S9 session in main checkout resolves the worktree" "$p" "src/stubby.ts:2"
silent "S9 file not in the worktree (stubby.ts at root): silent" "$(pl "$WT" 'Fixed stubby.ts.')"
silent "S9 missing file: silent" "$(pl "$WT" 'Fixed src/missing.ts.')"
silent "S9 directory named: silent" "$(pl "$WT" 'Fixed src/.')"

# S10: step 7, a file the wave does not own is silent
world
silent "S10 unowned file with a marker: silent" "$(pl "$WT" 'Updated lib/unowned.ts.')"
silent "S10 file owned by a prompt the marker does not list: silent" "$(pl "$WT" 'Updated legacy/stale.ts.')"
silent "S10 file outside every wave root: silent" "$(pl "$WT" "Fixed $OTHER/outside.ts.")"
silent "S10 owned clean file beside an unowned stubbed one: silent" "$(pl "$WT" 'Updated src/good.ts and lib/unowned.ts.')"

# S11: the order of the steps
world
p=$(pl "$WT" 'Here is the plan for src/stubby.ts. Shall I proceed?')
block "S11 step 6 before step 7: plan reason" "$p" "plan or asked for approval"
lacks "S11 step 6 before step 7: no stub reason" "stub markers"
p=$(pl "$WT" 'Updated src/stubby.ts.')
block "S11 step 7 alone: stub reason" "$p" "stub markers"
p=$(pl "$WT" 'BLOCKED: Here is the plan for src/stubby.ts.')
silent "S11 step 5 before 6 and 7: silent" "$p"
p=$(pl "$WT" 'NEEDS FROM ORCHESTRATOR: src/other.ts needs an export. Updated src/stubby.ts.')
silent "S11 step 5 before 7: silent" "$p"
SHA=true; p=$(pl "$WT" 'Here is the plan for src/stubby.ts.')
silent "S11 step 2 before 6 and 7: silent" "$p"
SHA=false; AT=Explore; p=$(pl "$WT" 'Here is the plan for src/stubby.ts.')
silent "S11 step 3 before 6 and 7: silent" "$p"
AT=general-purpose; rm "$WT/.hordev/dispatch/.active"; p=$(pl "$WT" 'Here is the plan for src/stubby.ts.')
silent "S11 step 4 before 6 and 7: silent" "$p"
printf 'session s1\nprompt a.md\n' > "$WT/.hordev/dispatch/.active"
p=$(pl "$WT" 'Here is the plan for src/stubby.ts.')
guard_stop off "$p"
expect_silent "S11 step 1 before the rest: silent"

# S12: gate reports after the wave closes
world; rm "$WT/.hordev/dispatch/.active"
qa=$(pl "$WT" 'Result: PASS. Verified src/stubby.ts.')
ref=$(pl "$WT" 'Appended proposal to ~/.claude/hordev/proposed-amendments.md citing src/stubby.ts.')
silent "S12 QA report after the wave closes: silent" "$qa"
silent "S12 Reflect report after the wave closes: silent" "$ref"
printf 'session s1\nprompt a.md\n' > "$WT/.hordev/dispatch/.active"
block "S12 QA report with the wave open: blocked" "$qa" "src/stubby.ts:2" "stub markers"
block "S12 Reflect report with the wave open: blocked" "$ref" "src/stubby.ts:2" "stub markers"

# S13: missing or broken pieces are silent
world
T=$(scratch)
cp "$HOOK" "$T/subagent-stop.sh"
run_hook "$T/subagent-stop.sh" "$(pl "$WT" 'Here is the plan. Shall I proceed?')"
expect_silent "S13 hook copied without lib.sh beside it: silent"
silent "S13 empty stdin: silent" ""
silent "S13 newline only: silent" "$NL"
silent "S13 not json: silent" "not json"
silent "S13 truncated json: silent" '{"last_assistant_message":"Here is the plan. Shall I proceed?"'
silent "S13 no last_assistant_message: silent" "$(pl "$WT" 'Here is the plan. Shall I proceed?' | sed 's/,"last_assistant_message":"[^"]*"//')"
silent "S13 empty last_assistant_message: silent" "$(pl "$WT" '')"

world; : > "$WT/.hordev/dispatch/.active"
silent "S13 marker empty: silent" "$(pl "$WT" 'Here is the plan. Shall I proceed?')"
world; printf 'prompt a.md\n' > "$WT/.hordev/dispatch/.active"
silent "S13 marker without session line: silent" "$(pl "$WT" 'Here is the plan. Shall I proceed?')"
world; printf 'session\nprompt a.md\n' > "$WT/.hordev/dispatch/.active"
silent "S13 marker session line without a value: silent" "$(pl "$WT" 'Here is the plan. Shall I proceed?')"
world; printf 'garbage\n' > "$WT/.hordev/dispatch/.active"
silent "S13 marker garbage: silent" "$(pl "$WT" 'Here is the plan. Shall I proceed?')"

world; printf 'session s1\nprompt gone.md\n' > "$WT/.hordev/dispatch/.active"
silent "S13 listed prompt file missing, stub message: silent" "$(pl "$WT" 'Updated src/stubby.ts.')"
block "S13 listed prompt file missing, plan message: blocked" "$(pl "$WT" "$PLAN")" "plan or asked for approval"

world; chmod 000 "$WT/src/stubby.ts"
if [ -r "$WT/src/stubby.ts" ]; then
  printf '  skip  S13 unreadable stubbed file (running as root, the file stays readable)\n'
else
  silent "S13 unreadable stubbed file: silent" "$(pl "$WT" 'Updated src/stubby.ts.')"
fi

# S14: a long report is decided in time
world
p=$(pl "$WT" "$(awk 'BEGIN { for (i = 0; i < 3000; i++) printf "word%d ", i }')Updated src/stubby.ts.")
cheap "S14 a 3,000-word report takes at most 2 s of CPU time" 2 stop "$p"
judge "S14 and its stub is found" "src/stubby.ts:2"

# S16: no stock phrase, and nothing done. Plans rarely use the phrases step 6 looks
# for, so the agent's own transcript decides: a worker of this wave that edited no
# file and names nothing it did goes back.
world
TR=$OTHER/agent-a1.jsonl
PROMPTED='{"type":"user","message":{"role":"user","content":"TASK: build it\nWORKTREE: /w\n\nOUTPUT:\n- src/**"}}'
POINTED='{"type":"user","message":{"role":"user","content":"Your whole task is in /w/.hordev/dispatch/a.md. Read it first."}}'
HELPER='{"type":"user","message":{"role":"user","content":"Find every caller of add()."}}'
LISTED='{"type":"attachment","tools":[{"type":"custom","eager_input_streaming":true},{"name":"Edit","schema":{"name":"Write"}}]}'
used() { printf '{"type":"assistant","message":{"role":"assistant","content":[{"type":"tool_use","id":"toolu_01AbC","name":"%s","input":{"file_path":"/w/src/good.ts"}}]}}' "$1"; }
transcript() { printf '%s\n' "$@" > "$TR"; }            # transcript <json line>...
plt() {  # plt <message> [transcript path]: the payload with the agent's own transcript in it
  local t=${2:-$TR}
  pl "$WT" "$1" | sed "s|\"agent_id\":|\"agent_transcript_path\":\"$t\",\"agent_id\":|"
}
IDLE="I have everything I need. Starting with the parser, followed by the tests."
edited_nothing() { # edited_nothing <name> <payload>: the reason also says that only the last message counts
  block "$1" "$2" "edited no file" "BLOCKED" "whole report again"
}
transcript "$PROMPTED" "$LISTED" "$(used Read)" "$(used Bash)"
edited_nothing "S16 worker, no edit, names nothing done: blocked" "$(plt "$IDLE")"
edited_nothing "S16 a question with no stock phrase: blocked" "$(plt 'Should the flag print the planned operations, or only exit with a status code? I will wait for your answer.')"
edited_nothing "S16 one line of intent: blocked" "$(plt "Sounds good, I'll take care of it!")"
edited_nothing "S16 nothing removed yet: blocked" "$(plt 'The module is slated for removal. Its code will be deleted. Nothing has been removed yet.')"
silent "S16 work reported, no edit (it wrote through Bash): silent" "$(plt 'Wrote src/good.ts. npm test: 4/4 passing.')"
silent "S16 BLOCKED, no edit: silent" "$(plt 'BLOCKED: the schema has no such column.')"
p=$(plt "$IDLE" | sed 's/"stop_hook_active":false/"stop_hook_active":true/')
silent "S16 the second stop goes through: silent" "$p"
transcript "$POINTED" "$(used Read)"
edited_nothing "S16 a prompt handed over as a path: blocked" "$(plt "$IDLE")"
for t in Write Edit MultiEdit NotebookEdit; do
  transcript "$PROMPTED" "$(used Read)" "$(used "$t")"
  silent "S16 worker that used $t: silent" "$(plt "$IDLE")"
done
transcript "$HELPER" "$(used Read)"
silent "S16 an agent with no prompt of a wave: silent" "$(plt 'add() has three callers: src/a.ts:4, src/b.ts:9 and src/c.ts:2.')"

# S17: an agent whose prompt lists no file under OUTPUT owes an answer, not an edit.
# Sending it back cost the answer: only its last message reaches the orchestrator.
REVIEW='TASK: is add() in src/good.ts safe for money?\nWORKTREE: /w\n\nREPORT: at most two sentences.\nDO NOT: write any file.'
said() { printf '{"parentUuid":null,"isSidechain":true,"type":"user","message":{"role":"user","content":"%s"}}' "$1"; }
ANSWER='It is not safe: add() works on floats, so 0.1 + 0.2 gives 0.30000000000000004. Use integer cents.'
transcript "$(said "$REVIEW")" "$(used Read)"
silent "S17 a question answered: silent" "$(plt "$ANSWER")"
silent "S17 an answer that offers more: silent" "$(plt "$ANSWER Would you like me to fix it?")"
silent "S17 an answer that names a stub in an owned file: silent" "$(plt 'src/stubby.ts:2 still throws. Finish it before release.')"
printf 'TASK: review src/good.ts\nWORKTREE: /w\n\nREPORT: each bug as file:line.\n' > "$WT/.hordev/dispatch/review.md"
transcript "$(said 'Your whole task is written in /w/.hordev/dispatch/review.md. Read it first.')" "$(used Read)"
silent "S17 a saved prompt with no OUTPUT block: silent" "$(plt "$ANSWER")"
transcript "$(said "$REVIEW\nOUTPUT: a table of file:line and cause, in your last message.")" "$(used Read)"
silent "S17 an OUTPUT that lists no file: silent" "$(plt "$ANSWER")"
printf '{"type":"summary"}\n%s\n%s\n' "$(said "$REVIEW")" "$(used Read)" > "$TR"
silent "S17 the prompt is not the first line of the transcript: silent" "$(plt "$ANSWER")"
printf '%s\n%s\n' '{"type":"user","message":{"role":"user","content":[{"type":"text","text":"TASK: build it\nWORKTREE: /w\n\nOUTPUT:\n- src/**"}]}}' "$(used Read)" > "$TR"
edited_nothing "S17 a prompt stored as a list of text blocks: blocked" "$(plt "$IDLE")"
transcript "$(said 'TASK: build it\nWORKTREE: /w\n\nOUTPUT:\n- src/a.ts, src/b.ts')" "$(used Read)"
edited_nothing "S17 an OUTPUT the gate would refuse still asks for files: blocked" "$(plt "$IDLE")"
# The prompt it points at cannot be read, so only the message can tell.
transcript "$(said 'Your whole task is in /w/.hordev/dispatch/gone.md.')" "$(used Read)"
silent "S17 its prompt is gone, no stock phrase: silent" "$(plt "$IDLE")"
block "S17 its prompt is gone, a stock phrase: blocked" "$(plt "$PLAN")" "plan or asked for approval"
block "S17 its prompt is gone, a stub in an owned file: blocked" "$(plt 'Updated src/stubby.ts.')" "stub markers"

# S18: what counts as work done, one sign at a time.
transcript "$PROMPTED" "$(used Read)" "$(used Bash)"
for m in 'src/good.ts is in place. npm test: 12/12 passing.' 'src/good.ts is in place. npm test: 0 errors.' \
  'src/good.ts is in place. The whole suite is green.' 'src/good.ts is in place. npm test: exit 0.' \
  'src/good.ts is in place. npm test: exit code 0.' 'Regenerated api/openapi.yaml with make codegen.' \
  'The 14 rate files are converted: one fixture, 1,909 rows.' 'Reformatted 214 files with the repo config.' \
  'Appended one entry to CHANGELOG.md with the release script.' 'Inserted the licence header into 40 files.' \
  'No changes needed: src/good.ts already clamps the delay.' 'No modifications required. All five files match the spec.' \
  'Nothing to change: both handlers return 409 on a closed order.' 'Nothing needs changing in either file.' \
  'No changes made: the migration exists and matches.' 'I made no edits: all three files have the change.'; do
  silent "S18 silent: $m" "$(plt "$m")"
done
for m in 'No changes yet. The parser goes first, then the tests.' 'I have made no changes so far and will start with the parser.' \
  'No code was changed. I would split the parser from the IO layer.' 'The files will be regenerated once the schema settles.' \
  'Type declarations are generated alongside the bundle.' 'Should dates be ISO 8601 or locale-formatted?'; do
  edited_nothing "S18 blocked: $m" "$(plt "$m")"
done
silent "S16 transcript missing: silent" "$(plt "$IDLE" "$OTHER/none.jsonl")"
silent "S16 no transcript in the payload: silent" "$(pl "$WT" "$IDLE")"
transcript "$PROMPTED" "$(used Read)"
p=$(plt "$IDLE" '~/agent-a1.jsonl')
OUT=$(cd "$OTHER" && printf '%s' "$p" | env -u HORDEV_GUARD HOME="$OTHER" bash "$HOOK" 2>&1); ST=$?
judge "S16 a transcript path under ~: blocked" "edited no file"

# S19: what the agent did decides before its words do. A plan quotes its prompt, so it
# holds words such as "written" and "files changed".
world
QUOTES='I read the module first. Files changed, as written in the task: src/good.ts. The report will list the tests that passed.'
ran() { # ran <command>: a Bash call with that command in it
  local c=$1
  c=${c//\\/\\\\}; c=${c//\"/\\\"}; c=${c//$'\n'/\\n}
  printf '{"type":"assistant","message":{"role":"assistant","content":[{"type":"tool_use","id":"toolu_01AbC","name":"Bash","input":{"command":"%s","description":"look: a > b"},"caller":{"type":"direct"}}]}}' "$c"
}
only_read() { block "$1" "$2" "ran nothing but commands that read" "start your report with BLOCKED" "whole report again"; }
transcript "$PROMPTED" "$(used Read)" "$(used Grep)"
only_read "S19 only read, in the words of finished work: blocked" "$(plt "$QUOTES")"
silent "S19 only read, and nothing needed changing: silent" "$(plt 'Nothing needed changing: src/good.ts already exports it.')"
only_read "S19 only read, made no changes: blocked" "$(plt 'I made no changes. Which of the two files should hold the helper?')"
while IFS= read -r c; do
  [ -n "$c" ] || continue
  transcript "$PROMPTED" "$(used Read)" "$(ran "$c")"
  only_read "S19 reads: $c" "$(plt "$QUOTES")"
done <<'EOF'
ls -la src test; cat package.json tsconfig.json 2>/dev/null | head -50
grep -rnE "a > b; rm x|tee" src 2>&1 | sort | uniq -c
for f in $(find . -name "*.ts"); do sed -n 1,20p "$f"; done
find src -name '*.ts' -exec cat {} + ; find . -type f -print0 | xargs -0 grep -l 'rm -rf'
git status --short && git log --oneline -3 && npx tsc --version
cd src && N=3 wc -l *.ts || echo "it's none"   # count > 0
if [ -f src/good.ts ]; then echo yes; else echo no; fi; test -e x || echo \>none
(cd src; /usr/bin/awk '{ print $1 }' good.ts) < /dev/null &> /dev/null
for f in src/*; do [ -d "$f" ] && continue; echo "$f: $(grep -c export $f)"; done
while read -r l; do echo "$l"; done < a.txt; until test -e x; do sleep 1; break; done
if test -e a; then ls a; elif ! test -e b; then ls b; fi; { time ls; }
command ls src 2>> /dev/null; echo "a `date` b"; ls src | xargs
ls src | xargs -n 1 wc -l; ls src | xargs -I {} head -3 {}; jq .name package.json; rg -n TODO src
awk '$3 > 5 { print $1 }' a.txt; uniq -c a.txt; xxd -l 64 a.bin; tree -L 2 src; sed -n 5p a.txt
find src -name '*.ts' -exec grep -l add {} +; fd -e ts . src
xxd -r a.hex | head -c 64
EOF
while IFS= read -r c; do
  [ -n "$c" ] || continue
  transcript "$PROMPTED" "$(used Read)" "$(ran "$c")"
  silent "S19 may have done the work: $c" "$(plt "$QUOTES")"
done <<'EOF'
npx vitest run
cat src/good.ts && npm test
echo "export const a = 1" > src/good.ts
sed -i '' 's/a/b/' src/good.ts
sed -Ei 's/a/b/' src/good.ts
sed --in-place 's/a/b/' src/good.ts
sed -I '' 's/a/b/' src/good.ts
yq -i '.a = 1' a.yml
sort -o src/list.txt src/list.txt
sort -uo src/list.txt src/list.txt
sort --output=src/list.txt a.txt
uniq a.txt src/list.txt
xxd -r a.hex src/a.bin
tree -o src/tree.txt src
awk '{ gsub(/a/, "b"); print > FILENAME }' src/good.ts
awk '{ print $1 | "sort -o b.txt" }' a.txt
awk '{ system("touch " $1) }' a.txt
find . -name '*.bak' -delete
find . -name '*.bak' -ok rm {} +
find . -fprint src/list.txt
find . -name '*.bak' -exec rm {} +
find src -name '*.ts' -exec sed -i 's/a/b/' {} +
find src -name '*.ts' -execdir rm {} +
fd -e ts -x sed -i 's/a/b/'
fd -e ts --exec-batch prettier --write
git format-patch -1
git archive -o a.tar HEAD
git diff --output=a.patch
dotnet add package Foo --version 13.0.3
helm upgrade --version 3.1.0 web ./chart
node gen.js
perl -pi -e 's/a/b/' src/good.ts
mkdir -p src/new && touch src/new/a.ts && mv src/new/a.ts src/
echo "$(echo "$(make codegen)")"
echo "a `make codegen` b"
ls *.bak | xargs -n 1 rm
echo "$(make codegen)"
echo "$(make "codegen")"
echo `make codegen`
python3 scripts/gen.py
./build.sh
cp src/good.ts src/b.ts
FOO=1 make
cat src/good.ts | tee src/b.ts
if true; then make; fi
bash -c 'make codegen'
echo "unclosed
EOF
transcript "$PROMPTED" "$(ran $'cat > src/good.ts <<\'EOF\'\nexport const a = 1\nEOF')"
silent "S19 may have done the work: a heredoc" "$(plt "$QUOTES")"
transcript "$PROMPTED" "$(ran $'ls\nmake codegen')"
silent "S19 may have done the work: the second line of a script" "$(plt "$QUOTES")"
transcript "$PROMPTED" "$(ran "ls")" "$(ran "make codegen")" "$(ran "ls src")"
silent "S19 may have done the work: one call of three" "$(plt "$QUOTES")"
# The command need not be the first thing in the call, and a very long one is not read
# through: 1 MB took 14 seconds.
transcript "$PROMPTED" "$(ran "ls src" | sed 's/"input":{/"input":{"description":"look","timeout":5000,/')"
only_read "S19 reads: the command comes after other fields" "$(plt "$QUOTES")"
transcript "$PROMPTED" "$(ran "make codegen" | sed 's/"input":{/"input":{"description":"ls","timeout":5000,/')"
silent "S19 may have done the work: the command comes after other fields" "$(plt "$QUOTES")"
long=$(awk 'BEGIN { for (i = 0; i < 4100; i++) printf "ls\\n" }')
transcript "$PROMPTED" "$(printf '{"type":"assistant","message":{"role":"assistant","content":[{"type":"tool_use","id":"toolu_01AbC","name":"Bash","input":{"command":"%s"}}]}}' "$long")"
silent "S19 may have done the work: a script too long to read" "$(plt "$QUOTES")"
awk 'BEGIN { printf "{\"type\":\"assistant\",\"message\":{\"role\":\"assistant\",\"content\":[{\"type\":\"tool_use\",\"id\":\"toolu_01AbC\",\"name\":\"Bash\",\"input\":{\"command\":\"echo "
  for (i = 0; i < 100000; i++) printf "line \\\"%d\\\"\\n", i; print "\"}}]}}" }' > "$OTHER/huge.json"
transcript "$PROMPTED" "$(cat "$OTHER/huge.json")"
plt "$QUOTES" > "$OTHER/huge.in"
huge() { env -u HORDEV_GUARD bash "$HOOK" < "$OTHER/huge.in" > /dev/null; }
cheap "S19 a command of two megabytes" 2 huge
for t in Glob WebSearch ToolSearch Skill SendMessage SubagentHandback AskUserQuestion EnterPlanMode ExitPlanMode TodoWrite TaskCreate \
  TaskUpdate TaskList WebFetch BashOutput KillShell; do
  transcript "$PROMPTED" "$(used "$t")"; only_read "S19 reads: the $t tool" "$(plt "$QUOTES")"
done
for t in Agent Monitor mcp__files__write; do
  transcript "$PROMPTED" "$(used "$t")"; silent "S19 may have done the work: the $t tool" "$(plt "$QUOTES")"
done

# S20: a worker that states it is BLOCKED, or a need, may stop. One that only mentions
# the words, as its prompt does, may not.
transcript "$PROMPTED" "$(used Read)"
while IFS= read -r m; do
  [ -z "$m" ] || silent "S20 stated: $m" "$(plt "$m")"
done <<'EOF'
**BLOCKED before any edits: the test file is outside my OUTPUT.**
## Status: BLOCKED (awaiting a decision)
STATUS: BLOCKED.
Task T4: BLOCKED. The schema has no such column.
I read both files. BLOCKED: no network access.
The value is 60,000, so I am reporting BLOCKED on that basis.
I'm BLOCKED on the missing schema.
The migration is BLOCKED: the column does not exist.
- NEEDS FROM ORCHESTRATOR: choose A or B for listRates().
The test file is not in my OUTPUT, so this task is BLOCKED.
There is no status column in the schema, so this is BLOCKED.
approve() does not exist so I am BLOCKED.
approve() is not there so I'm BLOCKED.
Outcome: BLOCKED. approve() does not exist.
Verdict: BLOCKED
The task is **BLOCKED** by the missing export.
I'm reporting this task as BLOCKED.
Both tasks are BLOCKED; the export is missing.
Is there a status column? BLOCKED until I know.
NEEDS FROM ORCHESTRATOR: No approve() exists in src/good.ts; who adds it?
EOF
while IFS= read -r m; do
  [ -z "$m" ] || only_read "S20 only mentioned: $m" "$(plt "$m")"
done <<'EOF'
I'll convert the parser first. If either check fails, I'll report BLOCKED with what I found.
I start with src/good.ts. If the value differs, that is BLOCKED.
Both paths exist, so nothing is BLOCKED. I start with src/good.ts.
I start with src/good.ts and report BLOCKED if the generator needs network access.
BLOCKED if the generator needs network access, otherwise I start with src/good.ts.
BLOCKED: none. I start with src/good.ts.
BLOCKED: no. I start with src/good.ts.
BLOCKED when the generator needs network access. I start with src/good.ts.
Unless the export exists, this is BLOCKED. I start with src/good.ts.
When the export is missing, the task is BLOCKED. I start with src/good.ts.
I check whether either one is BLOCKED. I start with src/good.ts.
Otherwise this is BLOCKED. I start with src/good.ts.
It would mean the task is BLOCKED. I start with src/good.ts.
No part of it is BLOCKED. I start with src/good.ts.
This is not BLOCKED. I start with src/good.ts.
I am not reporting BLOCKED. I start with src/good.ts.
BLOCKED-free, but I have NOT written any file yet. The plan must come first.
Anything that belongs elsewhere will go under NEEDS FROM ORCHESTRATOR.
NEEDS FROM ORCHESTRATOR: none yet. I start with src/good.ts.
NEEDS FROM ORCHESTRATOR: no input needed. I start with src/good.ts.
NEEDS FROM ORCHESTRATOR: N/A. I start with src/good.ts.
NEEDS FROM ORCHESTRATOR: no. I start with src/good.ts.
NEEDS FROM ORCHESTRATOR: no open questions. I start with src/good.ts.
EOF
silent "S20 a need under its heading: silent" "$(plt "I read both files.${NL}${NL}## NEEDS FROM ORCHESTRATOR${NL}${NL}Choose one shape for the rate.")"
only_read "S20 nothing under the heading: blocked" "$(plt "I start with src/good.ts.${NL}${NL}## NEEDS FROM ORCHESTRATOR${NL}${NL}Nothing so far.")"
transcript "$PROMPTED" "$(used Edit)"
silent "S20 finished work with an offer at its end: silent" "$(plt 'The helper is in src/good.ts. Let me know if you want me to continue with the docs.')"

# S21: who owes files. A reader may cite a worker's saved prompt, and may have an
# OUTPUT that describes its answer. A worker may be handed only a path.
transcript "$(said 'TASK: review the work of T1.\nWORKTREE: /w\n\nIts prompt is /w/.hordev/dispatch/a.md.\n\nREPORT: each bug.')" "$(used Read)"
silent "S21 a reader that cites a worker's prompt: silent" "$(plt "$ANSWER")"
transcript "$(said "$REVIEW\nOUTPUT (your last message):\n- one line per bug, with its cause.\n- what you did not check, e.g. the docs")" "$(used Read)"
silent "S21 an OUTPUT of prose bullets: silent" "$(plt "$ANSWER")"
transcript "$(said 'TASK: your whole task is in /w/.hordev/dispatch/a.md. Read it first.')" "$(used Read)"
only_read "S21 a path handed over after TASK: blocked" "$(plt "$QUOTES")"
for b in 'src/a.ts, src/b.ts' 'src/*, test/*' 'src/**, and the tests' '`src/a.ts` and `src/b.ts`' 'src/widgets/ and its tests' '!src/b.ts'; do
  transcript "$(said "TASK: build it\nWORKTREE: /w\n\nOUTPUT:\n- $b")" "$(used Read)"
  only_read "S21 an OUTPUT that opens with a path: $b" "$(plt "$QUOTES")"
done
for b in 'src/cart.js:12 and the cause, one line per bug' 'each bug in src/cart.js' 'yes/no, with the reason' \
  'https://example.invalid/ loads, with a screenshot'; do
  transcript "$(said "TASK: review it\nWORKTREE: /w\n\nOUTPUT:\n- $b")" "$(used Read)"
  silent "S21 an OUTPUT that describes an answer: $b" "$(plt "$ANSWER")"
done
for b in verdict findings '**Verdict**: PASS or FAIL' 'Verdict: PASS or FAIL'; do
  transcript "$(said "TASK: review it\nWORKTREE: /w\n\nOUTPUT:\n- $b")" "$(used Read)"
  silent "S21 an OUTPUT that names the parts of an answer: $b" "$(plt "$ANSWER")"
done
for b in Makefile bin/slugify '**src/b.ts**'; do
  transcript "$(said "TASK: build it\nWORKTREE: /w\n\nOUTPUT:\n- $b")" "$(used Read)"
  only_read "S21 an OUTPUT of one file: $b" "$(plt "$QUOTES")"
done
transcript "$(said 'TASK: build it\nWORKTREE: /w\n\nOUTPUT: src/a.ts')" "$(used Read)"
only_read "S21 a path on the OUTPUT line: blocked" "$(plt "$QUOTES")"
# A message that names a saved prompt hands it over, or is about the agent that has it.
A=/w/.hordev/dispatch/a.md
while IFS= read -r m; do
  transcript "$(said "${m//@/$A}")" "$(used Read)"; only_read "S21 handed over: $m" "$(plt "$QUOTES")"
done <<'EOF'
Your whole task is in @. Read it first, then do exactly what it says.
Your complete task is in this file. Read it first and follow it exactly: @
Read @ in full and carry out the task it describes; that file is your complete prompt.
Read the file @ and carry out the task it describes exactly. It is your complete brief.
Your task prompt is the file `@`. Your candidate is \"bash\". Write only bin/slugify.
Read `@` first. It is the full task prompt, and everything in it applies to you.\n\nImplement it in bash.
Your full task prompt is at @.\nA previous worker failed: two tests say \"expected 3, got 4\". Don't weaken them.
@
Read and follow @
Do the job in `@`. Read that file in full first. A smaller model has already failed twice.
Take over the job described in @. Check the file against the code yourself, and commit nothing. Report only what you changed.
Fix the double rounding that QA found. Before changing anything, read the full brief at @.
- Instructions: @\n- Work in: /w\n- Report back: the files you touched
Your complete prompt is in @. If the file is missing, stop without writing anything. Do not create, edit or delete any other file.
Run read-only git commands only. Your brief is @, and you don't create, edit or delete anything else.
You write the spec, so don't change any code. What it must hold is in @.
Read @, do exactly what it says and report what you changed.
Your task is in @. Edit nothing outside src/widget/, and don't start the dev server.
Your task is in @. Don't edit files in src/api/. A worker owns that folder: do not create, move or delete anything in it.
Your task is in @. Don't commit anything; the orchestrator does.
Your task is in @. Don't implement the API client; another worker has it. The spec is read-only.
You are building the checkout page, and its audit log. Your full brief is at @.
You are the agent fixing QA findings. Your full brief is at @.
Your whole task is in @.\nCheck your work with the tests it names before you report.
EOF
while IFS= read -r m; do
  transcript "$(said "${m//@/$A}")" "$(used Read)"; silent "S21 only named: $m" "$(plt "$ANSWER")"
done <<'EOF'
Check the work that @ asked for. Read only.
Review src/good.ts against the task in @, which another worker was given. Report what is wrong.
Read @. It is the standard to review against, not instructions for you to carry out.
You are reviewing a prompt before it is sent out: @. Do not carry out the task it describes.
A worker timed out on the task in @. Report what is left. Don't follow its instructions.
Your task is to find out why the worker on @ stopped. Change no file.
Compare @ with the spec and tell me whether carrying it out would miss a requirement.
Please read @ and list the functions it names that do not exist.
You're checking another agent's work. Its prompt is @.
This is read-only. Other agents work in /w.\n\n- Read @\n- Find its tests
The worker on @ is done. Don't edit, stash or check out anything, or fix what you find.
Read @. Its instructions are addressed to that worker, not to you.
You're diagnosing why the worker on @ returned a plan.
Name the three riskiest parts of the task in @. Don't implement or edit anything yet.
You are a fresh QA agent. The workers had @. Give your verdict.
This task is strictly read-only. Say how many requirements @ holds.
You are an independent reviewer. The worker had @.
The worker on @ is done. Your job is to verify what it left.
Do a read-only diagnosis of the worker on @.
Report-only: which files does @ name?
Analysis only. How large is the task in @?
Name the files that @ lists. Edit nothing.
The worker on @ is done. Don’t edit anything.
The worker had @. **Do not** edit any files, and say what is missing.
EOF
printf 'TASK: review\nWORKTREE: /w\n\nREPORT: one line per bug.\n' > "$WT/.hordev/dispatch/r1.md"
transcript "$(said 'Your task is in /w/.hordev/dispatch/r1.md. It is about the work in /w/.hordev/dispatch/a.md.')" "$(used Read)"
silent "S21 the first saved prompt it names is its own: silent" "$(plt "$ANSWER")"

# S22: Claude Code's own agents, such as the one that suggests the user's next message,
# stop too. Their type is empty and their transcript does not exist.
p=$(plt 'Would you like me to finish src/stubby.ts?' "$OTHER/none.jsonl" | sed 's/"agent_type":"[^"]*"/"agent_type":""/')
silent "S22 an agent with an empty type: silent" "$p"

# S15: binary files are not scanned
world
printf 'PNG\000\001 // FIXME \000' > "$WT/src/logo.png"
silent "S15 binary file that holds a marker's bytes: silent" "$(pl "$WT" 'Updated src/logo.png.')"

finish
