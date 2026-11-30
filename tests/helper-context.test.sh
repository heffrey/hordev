#!/usr/bin/env bash
# Native plugin hooks and later agent shells do not share exported variables.
set -uo pipefail
. "$(dirname "$0")/lib.sh"
scratch_dir=$(scratch)
trap 'rm -rf "$scratch_dir"' EXIT
package="$scratch_dir/plugin root \"quoted\""
project="$scratch_dir/consumer project"
state="$scratch_dir/user state"
mkdir -p "$package/skills/improving-hordev" "$package/scripts" "$project/.hordev"
cp "$REPO/scripts/runtime-env.sh" "$package/scripts/"
cp "$REPO/skills/improving-hordev/"*.sh "$REPO/skills/improving-hordev/SKILL.md" "$package/skills/improving-hordev/"
printf 'EVENT: native consumer fixture
SKILL: rapid-spec
COST: one-off
CLASS: spec-misread
RULE:
---
' > "$project/.hordev/run-log.md"

# A native Codex hook knows the runtime, even without the launcher. Its exports
# cannot be relied upon by a subsequent independently launched helper shell.
out=$(printf '{}' | env -u HORDEV_RUNTIME HORDEV_HOME="$state" HORDEV_ROOT="$package" HORDEV_PROJECT_DIR="$project" bash "$REPO/hooks/codex-reflect.sh")
assert_contains 'native hook exposes the resolved runtime' "$out" 'HORDEV_RUNTIME is codex.'
assert_contains 'native hook exposes its user-level state' "$out" "HORDEV_HOME is $state."
out=$(env -u HORDEV_RUNTIME -u HORDEV_HOME -u HORDEV_ROOT bash -c '
  export HORDEV_RUNTIME=codex HORDEV_HOME="$1" HORDEV_ROOT="$2"
  cd "$3" || exit
  bash "$HORDEV_ROOT/skills/improving-hordev/tally-classes.sh"
' fixture "$state" "$package" "$project")
assert_status 'fresh consumer shell can run the absolute packaged helper' "$?" 0
assert_contains 'fresh shell reads only its explicit native Codex index' "$out" 'spec-misread'
assert_contains 'native index points to the consumer log' "$(cat "$state/runs.md")" "$project/.hordev/run-log.md"

# Follow the actual malformed-log repair command from a consumer cwd. A quoted
# plugin path must survive both JSON and shell quoting, and exit 1 for a bad log
# rather than exit 127 for a missing project-relative script.
printf '
EVENT: malformed native followup
SKILL: horde-qa
---
' >> "$project/.hordev/run-log.md"
out=$(printf '{}' | HORDEV_HOME="$state" HORDEV_ROOT="$package" HORDEV_PROJECT_DIR="$project" bash "$REPO/hooks/codex-reflect.sh")
assert_json 'malformed recovery with a quoted plugin path is JSON' "$out"
if command -v jq >/dev/null 2>&1; then
  reason=$(printf '%s' "$out" | jq -r '.reason')
  repair="${reason#*): run }"
  repair="${repair%% on each named log*}"
  actual=$(cd "$project" && bash -c "$repair \"\$1\"" fixture "$project/.hordev/run-log.md" 2>&1)
  assert_status 'supplied absolute repair command executes the validator' "$?" 1
  assert_not_contains 'repair never looks for helper inside consumer project' "$actual" 'No such file or directory'
else
  printf '  skip  executing JSON repair payload (jq not installed)\n'
fi
finish
