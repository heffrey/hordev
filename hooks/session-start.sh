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

. "$(dirname "${BASH_SOURCE[0]}")/../scripts/runtime-env.sh"
ROOT="$HORDEV_ROOT"
SKILL="$ROOT/skills/using-hordev/SKILL.md"

# A missing entrypoint is not worth failing a session over.
[ -r "$SKILL" ] || exit 0

body=$(cat "$SKILL")
adapter="$ROOT/adapters/${HORDEV_RUNTIME}.md"
if [ -r "$adapter" ]; then
  body="$body"$'\n\n'"$(cat "$adapter")"
fi
body="$body"$'\n\n'"Active runtime: $HORDEV_RUNTIME. Plugin root: $ROOT. User-level state: $HORDEV_HOME."
if [ "$HORDEV_RUNTIME" = codex ]; then
  body="$body"$'\n'"Volume model: ${HORDEV_VOLUME_MODEL:-configured worker default}; bounded judgment model: ${HORDEV_JUDGMENT_MODEL:-inherit orchestrator}."
fi

# Escape one line at a time. Global substitutions over the full entrypoint are
# quadratic on macOS Bash 3.2 and can exceed the startup hook timeout.
printf '{"hookSpecificOutput":{"hookEventName":"SessionStart","additionalContext":"'
while IFS= read -r line || [ -n "$line" ]; do
  line=${line//\\/\\\\}
  line=${line//\"/\\\"}
  line=${line//$'\r'/\\r}
  line=${line//$'\t'/\\t}
  printf '%s\\n' "$line"
done <<< "$body"
printf '"}}\n'
