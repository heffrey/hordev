#!/usr/bin/env bash
# hooks/subagent-guard.sh (PreToolUse) against fixture payloads and projects.
set -uo pipefail
. "$(dirname "$0")/lib.sh"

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
  "timeout 60 git fetch origin"; do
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

# 9. Always-allowed destinations (.hordev/, ~/.claude/hordev/, /tmp/).
out=$(run_guard "{\"agent_id\":\"a1\",\"cwd\":\"$WT\",\"tool_name\":\"Write\",\"tool_input\":{\"file_path\":\"$WT/.hordev/run-log.md\"}}")
assert_empty "allows .hordev/ artifact writes" "$out"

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

finish
