#!/usr/bin/env bash
set -uo pipefail
. "$(dirname "$0")/lib.sh"
fixture=$(scratch)
trap 'rm -rf "$fixture"' EXIT
mkdir -p "$fixture/skills/example" "$fixture/adapters"
printf 'Dispatch one volume agent. Read ../../adapters/codex.md.\n' > "$fixture/skills/example/SKILL.md"
printf 'Agent({model: "haiku"})\n' > "$fixture/adapters/claude.md"
bash "$REPO/scripts/check-portability.sh" "$fixture" >/dev/null 2>&1
assert_status "runtime mechanics are allowed in adapters" "$?" 0
for instruction in 'Agent({model: "haiku"})' 'Call EnterWorktree.' 'Use ~/.claude/hordev/runs.md' 'A finished agent has no context left' '{{subagent||teammate}}' 'Use TodoWrite for the plan.' 'Wait with TaskOutput.' 'Use the Skill tool.' 'collaboration.spawn_agent({})' 'Store state in ~/.codex/hordev'; do
  printf '%s\n' "$instruction" > "$fixture/skills/example/reference.md"
  bash "$REPO/scripts/check-portability.sh" "$fixture" >/dev/null 2>&1
  assert_status "shared reference rejects $instruction" "$?" 1
done
bash "$REPO/scripts/check-portability.sh" >/dev/null 2>&1
assert_status "maintained shared library passes portability check" "$?" 0
finish
