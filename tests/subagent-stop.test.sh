#!/usr/bin/env bash
# hooks/subagent-stop.sh (SubagentStop) against fixture worker reports.
set -uo pipefail
. "$(dirname "$0")/lib.sh"

HOOK="$REPO/hooks/subagent-stop.sh"

run_stop() { # run_stop <stdin-json>
  printf '%s' "$1" | bash "$HOOK"
}

P=$(scratch)
WT="$P/.claude/worktrees/horde-1"
mkdir -p "$WT/.hordev/dispatch" "$WT/src"
cat > "$WT/.hordev/dispatch/task-a.md" <<'EOF'
OUTPUT:
- src/good.ts
- src/stubby.ts
EOF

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

# 7. QA verifier and Reflect reports are never blocked.
out=$(run_stop "{\"cwd\":\"$WT\",\"agent_id\":\"qa1\",\"last_assistant_message\":\"Result: PASS. Verified src/stubby.ts.\"}")
assert_empty "QA verifier report allowed" "$out"

out=$(run_stop "{\"cwd\":\"$WT\",\"agent_id\":\"ref1\",\"last_assistant_message\":\"Appended proposal to ~/.claude/hordev/proposed-amendments.md citing src/stubby.ts.\"}")
assert_empty "Reflect report allowed" "$out"

# 8. No active dispatch directory -> silent.
NODISP=$(scratch)
mkdir -p "$NODISP/.hordev"
out=$(run_stop "{\"cwd\":\"$NODISP\",\"agent_id\":\"a1\",\"last_assistant_message\":\"Here is the implementation plan.\"}")
assert_empty "no dispatch dir stays silent" "$out"

# 9. HORDEV_GUARD=off disables hook.
out=$(printf '%s' "{\"cwd\":\"$WT\",\"agent_id\":\"a1\",\"last_assistant_message\":\"Here is the implementation plan.\"}" | HORDEV_GUARD=off bash "$HOOK")
assert_empty "HORDEV_GUARD=off disables SubagentStop" "$out"

finish
