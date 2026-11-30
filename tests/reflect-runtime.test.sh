#!/usr/bin/env bash
# Runtime path selection and Git worktrees outside the primary checkout.
set -uo pipefail
. "$(dirname "$0")/lib.sh"
HOOK="$REPO/hooks/reflect.sh"
S=$(scratch)
S=$(cd "$S" && pwd -P)
trap 'rm -rf "$S"' EXIT

entry() {
  printf 'EVENT: %s\nSKILL: horde-qa\nCOST: one-off\nCLASS: %s\nRULE:\n---\n' "$1" "${2:-other}"
}

mkdir -p "$S/project/.hordev" "$S/fake home" "$S/codex home"
entry 'codex default path' > "$S/project/.hordev/run-log.md"
out=$(printf '{}' | env -u HORDEV_HOME HORDEV_RUNTIME=codex HOME="$S/fake home" CODEX_HOME="$S/codex home" HORDEV_PROJECT_DIR="$S/project" CLAUDE_PROJECT_DIR="$S/wrong" HORDEV_ROOT="$REPO" bash "$HOOK")
assert_contains 'Codex finds explicit project instead of Claude project' "$out" '"decision":"block"'
assert_contains 'Codex reason uses the neutral model role' "$out" 'bounded-judgment agent'
assert_contains 'Codex reason names resolved CODEX_HOME state directory' "$out" "HORDEV_HOME is $S/codex home/hordev."
[ -f "$S/codex home/hordev/runs.md" ] && pass 'Codex index uses CODEX_HOME' || fail 'Codex index uses CODEX_HOME'
[ ! -e "$S/fake home/.claude" ] && pass 'Codex does not create Claude state' || fail 'Codex does not create Claude state'
out=$(env -u HORDEV_HOME HORDEV_RUNTIME=codex HOME="$S/fake home" CODEX_HOME="$S/codex home" bash "$REPO/skills/improving-hordev/tally-classes.sh")
assert_contains 'tally uses the same Codex state directory' "$out" 'other'

# A native Codex process may inherit Claude variables, but its cwd is its project.
mkdir -p "$S/codex cwd/.hordev"
entry 'Codex cwd with inherited Claude project' > "$S/codex cwd/.hordev/run-log.md"
out=$(cd "$S/codex cwd" && printf '{}' | env -u HORDEV_PROJECT_DIR HORDEV_RUNTIME=codex HORDEV_HOME="$S/inherited-env state" CLAUDE_PROJECT_DIR="$S/wrong" bash "$HOOK")
assert_contains 'Codex ignores an inherited Claude project when neutral override is absent' "$out" '"decision":"block"'
assert_contains 'Codex indexes its own cwd rather than the inherited Claude project' "$(cat "$S/inherited-env state/runs.md")" "$S/codex cwd/.hordev/run-log.md"

entry 'codex fallback path' >> "$S/project/.hordev/run-log.md"
out=$(printf '{}' | env -u HORDEV_HOME -u CODEX_HOME HORDEV_RUNTIME=codex HOME="$S/fake home" HORDEV_PROJECT_DIR="$S/project" bash "$HOOK")
[ -f "$S/fake home/.codex/hordev/runs.md" ] && pass 'Codex default is under .codex when CODEX_HOME is unset' || fail 'Codex default is under .codex when CODEX_HOME is unset'

entry 'Claude backwards compatibility' >> "$S/project/.hordev/run-log.md"
out=$(printf '{}' | env -u HORDEV_HOME HORDEV_RUNTIME=claude HOME="$S/fake home" HORDEV_PROJECT_DIR="$S/project" bash "$HOOK")
[ -f "$S/fake home/.claude/hordev/runs.md" ] && pass 'Claude keeps its existing default state directory' || fail 'Claude keeps its existing default state directory'

# A real repository with an external worktree whose name requires JSON escaping.
primary="$S/repo"
external="$S/external worktree \"quoted\""
git init -q "$primary"
git -C "$primary" -c user.name=Fixture -c user.email=fixture@example.test commit --allow-empty -qm initial
git -C "$primary" worktree add -qb fixture-external "$external" >/dev/null 2>&1
mkdir -p "$primary/.hordev" "$external/.hordev"
entry 'primary log' agent-git > "$primary/.hordev/run-log.md"
entry 'external log' resource > "$external/.hordev/run-log.md"
out=$(printf '{}' | HORDEV_PROJECT_DIR="$external" HORDEV_HOME="$S/git state" bash "$HOOK")
assert_contains 'session in external worktree scans primary checkout' "$out" '.hordev/run-log.md'
assert_contains 'external worktree is indexed with a literal path' "$(cat "$S/git state/runs.md")" "$external/.hordev/run-log.md"
assert_contains 'primary checkout is indexed too' "$(cat "$S/git state/runs.md")" "$primary/.hordev/run-log.md"
assert_json 'external worktree reason escapes quoted paths' "$out"
assert_empty 'registered and primary discovery do not duplicate paths' "$(sort "$S/git state/runs.md" | uniq -d)"
out=$(printf '{}' | HORDEV_PROJECT_DIR="$primary" HORDEV_HOME="$S/git state" bash "$HOOK")
assert_empty 'unchanged external worktree is not reflected twice' "$out"

# Two different logs from one repository are not two distinct projects.
out=$(printf '{}' | HORDEV_PROJECT_DIR="$external" HORDEV_HOME="$S/git state" HORDEV_CONVERGE_RUNS=2 HORDEV_CONVERGE_PROJECTS=2 bash "$HOOK")
assert_not_contains 'external worktree is not counted as another project' "$out" 'converged'
[ ! -e "$S/git state/dormant" ] && pass 'one repository cannot meet a two-project convergence threshold' || fail 'one repository cannot meet a two-project convergence threshold'
out=$(printf '{}' | HORDEV_PROJECT_DIR="$external" HORDEV_HOME="$S/git state" HORDEV_CONVERGE_RUNS=2 HORDEV_CONVERGE_PROJECTS=1 bash "$HOOK")
assert_contains 'same fixture converges when one project suffices' "$out" 'converged'

# Non-Git fixture runs at the neutral conventional path remain discoverable.
mkdir -p "$S/neutral/.hordev/worktrees/run-a/.hordev" "$S/neutral/.hordev/worktrees/run-b/.hordev"
entry 'neutral run' > "$S/neutral/.hordev/worktrees/run-b/.hordev/run-log.md"
out=$(printf '{}' | HORDEV_PROJECT_DIR="$S/neutral/.hordev/worktrees/run-a" HORDEV_HOME="$S/neutral state" bash "$HOOK")
assert_contains 'neutral conventional worktree discovery scans sibling runs' "$out" '.hordev/worktrees/run-b/.hordev/run-log.md'
finish
