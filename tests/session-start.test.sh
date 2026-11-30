#!/usr/bin/env bash
set -uo pipefail
. "$(dirname "$0")/lib.sh"
for runtime in claude codex; do
  out=$(HORDEV_RUNTIME="$runtime" HORDEV_HOME="/tmp/hordev state" bash "$REPO/hooks/session-start.sh")
  assert_json "$runtime startup is valid JSON" "$out"
  assert_contains "$runtime startup embeds entrypoint" "$out" '# Using hordev'
  assert_contains "$runtime startup embeds selected adapter" "$out" "Active runtime: $runtime."
  assert_contains "$runtime startup exposes resolved state directory" "$out" 'User-level state: /tmp/hordev state.'
  if [ "$runtime" = codex ]; then
    assert_contains "Codex startup includes its mechanics" "$out" '# Codex adapter'
    assert_not_contains "Codex startup excludes Claude model calls" "$out" 'model: \"haiku\"'
  else
    assert_contains "Claude startup includes its mechanics" "$out" '# Claude Code adapter'
    assert_not_contains "Claude startup excludes Codex adapter" "$out" '# Codex adapter'
  fi
done
out=$(HORDEV_HOME="/tmp/hordev state" bash "$REPO/hooks/codex-session-start.sh")
assert_contains "Codex wrapper selects Codex even without caller environment" "$out" 'Active runtime: codex.'
fixture=$(scratch)
trap 'rm -rf "$fixture"' EXIT
mkdir -p "$fixture/skills/using-hordev"
printf 'A "quote", a \\backslash,\ta tab\rand a carriage return.\nSecond line.\n' > "$fixture/skills/using-hordev/SKILL.md"
out=$(HORDEV_ROOT="$fixture" HORDEV_RUNTIME=codex HORDEV_HOME=/tmp/state bash "$REPO/hooks/session-start.sh")
assert_json "special characters are valid JSON" "$out"
if command -v jq >/dev/null 2>&1; then
  decoded=$(printf '%s' "$out" | jq -r '.hookSpecificOutput.additionalContext')
  expected=$(cat "$fixture/skills/using-hordev/SKILL.md")
  assert_contains "JSON encoding preserves the original skill text" "$decoded" "$expected"
fi
finish
