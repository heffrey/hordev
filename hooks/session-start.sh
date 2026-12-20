#!/usr/bin/env bash
# Inject the hordev entrypoint skill at session start.
#
# Without this, using-hordev is a file nobody reads and the session runs on
# whatever default posture the harness came with. The entrypoint is what makes
# the rest of the library reachable, so it loads unconditionally.
#
# Deliberately depends on nothing but bash. An earlier version shelled out to
# python3 to encode the JSON, which fails with exit 127 where python3 is absent
# and, worse, exit 1 behind macOS's Xcode stub — an error notice on every single
# session start.
set -uo pipefail

ROOT="${CLAUDE_PLUGIN_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
SKILL="$ROOT/skills/using-hordev/SKILL.md"

# A missing entrypoint is not worth failing a session over.
[ -r "$SKILL" ] || exit 0

# Escaped one line at a time: Bash 3.2 substitution on the whole skill as one
# string is quadratic. Backslashes come first within each line, or the escapes
# added below get escaped again. The last line may lack a newline, so it is
# printed without the \n escape.
escape_line() {
  line=${line//\\/\\\\}
  line=${line//\"/\\\"}
  line=${line//$'\r'/\\r}
  line=${line//$'\t'/\\t}
}

printf '{"hookSpecificOutput":{"hookEventName":"SessionStart","additionalContext":"'
while IFS= read -r line; do
  escape_line
  printf '%s\\n' "$line"
done < "$SKILL"
if [ -n "$line" ]; then
  escape_line
  printf '%s' "$line"
fi
printf '"}}\n'
