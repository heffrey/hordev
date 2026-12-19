#!/usr/bin/env bash
# Behavioral evaluation runner for hordev skills.
#
#   evals/run-evals.sh --dry-run      validate scenarios and skill refs offline (runs in CI)
#   evals/run-evals.sh [id-filter]    run scenarios against fresh `claude -p` sessions
#
# Depends on bash (3.2+) and POSIX tools only (awk, grep, sed).
set -uo pipefail

REPO="$(cd "$(dirname "$0")/.." && pwd)"
SCENARIOS="${HORDEV_EVAL_SCENARIOS:-$REPO/evals/scenarios.md}"

DRY_RUN=0
FILTER=""
for arg in "$@"; do
  case "$arg" in
    --dry-run) DRY_RUN=1 ;;
    *) FILTER="$arg" ;;
  esac
done

[ -r "$SCENARIOS" ] || { echo "run-evals.sh: cannot read $SCENARIOS" >&2; exit 2; }

if [ "$DRY_RUN" -eq 0 ] && ! command -v claude >/dev/null 2>&1; then
  echo "run-evals.sh: 'claude' CLI not found on PATH. Use --dry-run offline." >&2
  exit 2
fi

# Emit tab-separated rows: ID, SKILL, MODEL, PROMPT, MUST_MATCH, MUST_NOT_MATCH.
parse_scenarios() {
  awk '
    function flush() {
      if (id == "") return
      printf "%s\t%s\t%s\t%s\t%s\t%s\n", id, skill, model, prompt, must, must_not
      id = skill = model = prompt = must = must_not = ""
    }
    /^---[[:space:]]*$/ { flush(); next }
    /^ID:[[:space:]]*/ { id = substr($0, 4); sub(/^[[:space:]]+/, "", id); next }
    /^SKILL:[[:space:]]*/ { skill = substr($0, 7); sub(/^[[:space:]]+/, "", skill); next }
    /^MODEL:[[:space:]]*/ { model = substr($0, 7); sub(/^[[:space:]]+/, "", model); next }
    /^PROMPT:[[:space:]]*/ { prompt = substr($0, 8); sub(/^[[:space:]]+/, "", prompt); next }
    /^MUST_MATCH:[[:space:]]*/ { must = substr($0, 12); sub(/^[[:space:]]+/, "", must); next }
    /^MUST_NOT_MATCH:[[:space:]]*/ { must_not = substr($0, 16); sub(/^[[:space:]]+/, "", must_not); next }
    END { flush() }
  ' "$SCENARIOS"
}

rows=$(parse_scenarios)
if [ -z "$rows" ]; then
  echo "run-evals.sh: no scenarios found in $SCENARIOS" >&2
  exit 1
fi

pass=0
fail=0
while IFS="$(printf '\t')" read -r id skill model prompt must must_not; do
  [ -n "$id" ] || continue
  case "$id" in *"$FILTER"*) ;; *) continue ;; esac

  skill_file="$REPO/skills/$skill/SKILL.md"
  if [ ! -r "$skill_file" ]; then
    printf '  FAIL  %s (missing skill %s)\n' "$id" "$skill_file"
    fail=$((fail + 1))
    continue
  fi
  if [ -z "$model" ] || [ -z "$prompt" ] || [ -z "$must" ]; then
    printf '  FAIL  %s (incomplete scenario fields)\n' "$id"
    fail=$((fail + 1))
    continue
  fi

  if [ "$DRY_RUN" -eq 1 ]; then
    printf '  ok    %s (%s on %s)\n' "$id" "$skill" "$model"
    pass=$((pass + 1))
    continue
  fi

  full_prompt=$(printf 'Follow this skill strictly.\n\n%s\n\n---\nScenario:\n%s\n' "$(cat "$skill_file")" "$prompt")
  out=$(printf '%s' "$full_prompt" | claude -p --model "$model" --no-session-persistence 2>&1 || true)

  ok=1
  if ! printf '%s' "$out" | grep -qiE "$must"; then
    printf '  FAIL  %s (missing expected match: %s)\n' "$id" "$must"
    ok=0
  fi
  if [ -n "$must_not" ] && printf '%s' "$out" | grep -qiE "$must_not"; then
    printf '  FAIL  %s (matched forbidden pattern: %s)\n' "$id" "$must_not"
    ok=0
  fi
  if [ "$ok" -eq 1 ]; then
    printf '  ok    %s (%s on %s)\n' "$id" "$skill" "$model"
    pass=$((pass + 1))
  else
    fail=$((fail + 1))
  fi
done <<< "$rows"

printf '%d passed, %d failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
