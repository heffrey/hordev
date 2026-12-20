#!/usr/bin/env bash
# Behavioral evaluation runner for hordev skills.
#
# Why: a skill is only tested by what a fresh model does with it. Each skill has
# a scenario file, and every MUST_MATCH and MUST_NOT_MATCH is checked on its own,
# so a reply that gets one required point and misses another fails. --skills runs
# the same scenarios against another skill tree, to compare two versions.
#
#   evals/run-evals.sh --dry-run                        validate scenarios offline
#   evals/run-evals.sh [--skills <dir>] [--jobs <n>] [filter]
#
# A filter keeps the scenarios whose ID contains it, or whose skill is named by it.
#
# Depends on bash (3.2+) and POSIX tools only.
set -uo pipefail

REPO="$(cd "$(dirname "$0")/.." && pwd)"
SCEN_DIR="${HORDEV_EVAL_SCENARIOS:-$REPO/evals/scenarios}"
SKILL_ROOT="$REPO/skills"
JOBS=4
DRY_RUN=0
FILTER=""

usage() {
  echo "usage: run-evals.sh [--dry-run] [--skills <dir>] [--jobs <n>] [filter]" >&2
  exit 2
}

while [ $# -gt 0 ]; do
  case "$1" in
    --dry-run) DRY_RUN=1 ;;
    --skills) [ $# -ge 2 ] || usage; SKILL_ROOT="$2"; shift ;;
    --jobs) [ $# -ge 2 ] || usage; JOBS="$2"; shift ;;
    -*) usage ;;
    *) FILTER="$1" ;;
  esac
  shift
done

case "$JOBS" in ''|*[!0-9]*) usage ;; esac
[ "$JOBS" -ge 1 ] || usage
[ -d "$SKILL_ROOT" ] || { echo "run-evals.sh: no skill tree at $SKILL_ROOT" >&2; exit 2; }
SKILL_ROOT="$(cd "$SKILL_ROOT" && pwd)"
[ -d "$SCEN_DIR" ] || { echo "run-evals.sh: no scenario directory at $SCEN_DIR" >&2; exit 2; }

if [ "$DRY_RUN" -eq 0 ] && ! command -v claude >/dev/null 2>&1; then
  echo "run-evals.sh: 'claude' CLI not found on PATH. Use --dry-run offline." >&2
  exit 2
fi

TMP="$(mktemp -d "${TMPDIR:-/tmp}/hordev-evals.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT
# claude starts here. It tells the model its folder, branch and recent commits, and
# in a clone of hordev those name the rules being tested.
mkdir "$TMP/empty"

# trim <text>: sets T to the text without leading or trailing whitespace.
trim() {
  T="$1"
  T="${T#"${T%%[![:space:]]*}"}"
  T="${T%"${T##*[![:space:]]}"}"
}

# Scenario fields live in arrays indexed by scenario. Patterns and overlay paths
# live in flat arrays that record which scenario they belong to.
n=0; nmu=0; nno=0; nwi=0
for f in "$SCEN_DIR"/*.md; do
  [ -f "$f" ] || continue
  seen=0; open=0; cur=-1
  while IFS= read -r line || [ -n "$line" ]; do
    trim "$line"; t=$T
    if [ "$seen" -eq 0 ]; then
      # Text before the first "---" is a comment for readers.
      [ "$t" = "---" ] && seen=1
      continue
    fi
    case "$t" in
      ---) open=0; continue ;;
      ID:*) if [ "$open" -eq 1 ] && [ -n "${SC_ID[$cur]}" ]; then open=0; fi ;;
      SKILL:*|MODEL:*|PROMPT:*|WITH:*|MUST_MATCH:*|MUST_NOT_MATCH:*) ;;
      *) continue ;;
    esac
    if [ "$open" -eq 0 ]; then
      cur=$n; n=$((n + 1)); open=1
      SC_ID[$cur]=""; SC_FILE[$cur]="${f##*/}"
      SC_SKILL[$cur]=""; SC_MODEL[$cur]=""; SC_PROMPT[$cur]=""
    fi
    trim "${t#*:}"; val=$T
    case "$t" in
      ID:*) SC_ID[$cur]=$val ;;
      SKILL:*) SC_SKILL[$cur]=$val ;;
      MODEL:*) SC_MODEL[$cur]=$val ;;
      PROMPT:*) SC_PROMPT[$cur]=$val ;;
      WITH:*) WI_SC[$nwi]=$cur; WI_PATH[$nwi]=$val; nwi=$((nwi + 1)) ;;
      MUST_MATCH:*) MU_SC[$nmu]=$cur; MU_PAT[$nmu]=$val; nmu=$((nmu + 1)) ;;
      MUST_NOT_MATCH:*) NO_SC[$nno]=$cur; NO_PAT[$nno]=$val; nno=$((nno + 1)) ;;
    esac
  done < "$f"
done

if [ "$n" -eq 0 ]; then
  echo "run-evals.sh: no scenarios found in $SCEN_DIR" >&2
  exit 1
fi

# pattern_ok <ere>: false when grep -E rejects the pattern (exit status 2).
pattern_ok() {
  grep -E -e "$1" </dev/null >/dev/null 2>&1
  [ $? -ne 2 ]
}

# problem <index> <text>: records why a scenario cannot run.
problem() {
  if [ -n "${RS[$1]}" ]; then RS[$1]="${RS[$1]}; $2"; else RS[$1]=$2; fi
}

RS=()
i=0
while [ "$i" -lt "$n" ]; do RS[$i]=""; i=$((i + 1)); done

# Validate every scenario, whether or not the id filter selects it.
i=0
while [ "$i" -lt "$n" ]; do
  [ -n "${SC_ID[$i]}" ] || problem "$i" "no ID"
  [ -n "${SC_SKILL[$i]}" ] || problem "$i" "no SKILL"
  [ -n "${SC_MODEL[$i]}" ] || problem "$i" "no MODEL"
  [ -n "${SC_PROMPT[$i]}" ] || problem "$i" "no PROMPT"
  if [ -n "${SC_SKILL[$i]}" ] && [ ! -r "$SKILL_ROOT/${SC_SKILL[$i]}/SKILL.md" ]; then
    problem "$i" "missing skill ${SC_SKILL[$i]}"
  fi
  c=0; k=0
  while [ "$k" -lt "$nmu" ]; do
    if [ "${MU_SC[$k]}" -eq "$i" ]; then
      c=$((c + 1))
      if [ -z "${MU_PAT[$k]}" ]; then
        problem "$i" "empty MUST_MATCH"
      elif ! pattern_ok "${MU_PAT[$k]}"; then
        problem "$i" "bad pattern ${MU_PAT[$k]}"
      fi
    fi
    k=$((k + 1))
  done
  [ "$c" -gt 0 ] || problem "$i" "no MUST_MATCH"
  k=0
  while [ "$k" -lt "$nno" ]; do
    if [ "${NO_SC[$k]}" -eq "$i" ]; then
      if [ -z "${NO_PAT[$k]}" ]; then
        problem "$i" "empty MUST_NOT_MATCH"
      elif ! pattern_ok "${NO_PAT[$k]}"; then
        problem "$i" "bad pattern ${NO_PAT[$k]}"
      fi
    fi
    k=$((k + 1))
  done
  i=$((i + 1))
done

# An ID used twice is a failure in both files.
i=0
while [ "$i" -lt "$n" ]; do
  j=$((i + 1))
  while [ "$j" -lt "$n" ]; do
    if [ -n "${SC_ID[$i]}" ] && [ "${SC_ID[$i]}" = "${SC_ID[$j]}" ]; then
      problem "$i" "ID also in ${SC_FILE[$j]}"
      problem "$j" "ID also in ${SC_FILE[$i]}"
    fi
    j=$((j + 1))
  done
  i=$((i + 1))
done

pass=0
fail=0
matched=0
Q=(); q=0
i=0
while [ "$i" -lt "$n" ]; do
  if [ -n "${RS[$i]}" ]; then
    printf '  FAIL  %s (%s: %s)\n' "${SC_ID[$i]:-?}" "${SC_FILE[$i]}" "${RS[$i]}"
    fail=$((fail + 1))
  fi
  case "${SC_ID[$i]}" in *"$FILTER"*) hit=1 ;; *) hit=0 ;; esac
  [ "${SC_SKILL[$i]}" = "$FILTER" ] && hit=1
  if [ "$hit" -eq 1 ]; then
    matched=$((matched + 1))
    if [ -z "${RS[$i]}" ]; then Q[$q]=$i; q=$((q + 1)); fi
  fi
  i=$((i + 1))
done

if [ "$matched" -eq 0 ]; then
  echo "run-evals.sh: no scenario matches '$FILTER'" >&2
  exit 1
fi

# run_one <index>: prints one scenario's report. Returns 0 when it passes.
run_one() {
  local i=$1 id skill model prompt skill_dir body full reply err k pat detail="" bad=0 without=""
  id=${SC_ID[$i]}; skill=${SC_SKILL[$i]}; model=${SC_MODEL[$i]}; prompt=${SC_PROMPT[$i]}
  if [ "$DRY_RUN" -eq 1 ]; then
    printf '  ok    %s (%s on %s)\n' "$id" "$skill" "$model"
    return 0
  fi

  skill_dir="$SKILL_ROOT/$skill"
  body="Follow this skill strictly."$'\n\n'"$(cat "$skill_dir/SKILL.md")"$'\n\n'
  k=0
  while [ "$k" -lt "$nwi" ]; do
    if [ "${WI_SC[$k]}" -eq "$i" ]; then
      if [ -r "$skill_dir/${WI_PATH[$k]}" ]; then
        body="$body$(cat "$skill_dir/${WI_PATH[$k]}")"$'\n\n'
      else   # an older tree may hold that text in SKILL.md, so run it and say so
        without="$without, without ${WI_PATH[$k]}"
      fi
    fi
    k=$((k + 1))
  done
  full="$body---"$'\n'"Scenario:"$'\n'"$prompt"$'\n'

  err="$TMP/$i.err"
  reply=$( cd "$TMP/empty" || exit; unset CLAUDECODE; printf '%s' "$full" | claude -p --model "$model" --safe-mode --tools "" --no-session-persistence 2>"$err" ) || true

  if [ -z "$(printf '%s' "$reply" | tr -d ' \t\n\r')" ]; then
    printf '  FAIL  %s (%s on %s)%s\n        no reply\n' "$id" "$skill" "$model" "$without"
    if [ -s "$err" ]; then sed -n '1,3p' "$err" | sed 's/^/        stderr: /'; fi
    return 1
  fi

  k=0
  while [ "$k" -lt "$nmu" ]; do
    if [ "${MU_SC[$k]}" -eq "$i" ]; then
      pat=${MU_PAT[$k]}
      if ! grep -qiE -e "$pat" <<<"$reply"; then
        detail="$detail        missing expected match: $pat"$'\n'
        bad=1
      fi
    fi
    k=$((k + 1))
  done
  k=0
  while [ "$k" -lt "$nno" ]; do
    if [ "${NO_SC[$k]}" -eq "$i" ]; then
      pat=${NO_PAT[$k]}
      if grep -qiE -e "$pat" <<<"$reply"; then
        detail="$detail        matched forbidden pattern: $pat"$'\n'
        bad=1
      fi
    fi
    k=$((k + 1))
  done

  if [ "$bad" -eq 0 ]; then
    printf '  ok    %s (%s on %s)%s\n' "$id" "$skill" "$model" "$without"
    return 0
  fi
  printf '  FAIL  %s (%s on %s)%s\n%s' "$id" "$skill" "$model" "$without" "$detail"
  printf '%s\n' "$reply" | sed -n '1,20p' | sed 's/^/        | /'
  return 1
}

# Run in batches of JOBS. Each job writes its report to a file; reports are
# printed in scenario order once their batch has finished.
pos=0
while [ "$pos" -lt "$q" ]; do
  end=$((pos + JOBS))
  if [ "$end" -gt "$q" ]; then end=$q; fi
  k=$pos
  while [ "$k" -lt "$end" ]; do
    i=${Q[$k]}
    ( run_one "$i"; echo $? > "$TMP/$i.rc" ) > "$TMP/$i.out" 2>&1 &
    k=$((k + 1))
  done
  wait
  k=$pos
  while [ "$k" -lt "$end" ]; do
    i=${Q[$k]}
    cat "$TMP/$i.out"
    if [ "$(cat "$TMP/$i.rc" 2>/dev/null)" = "0" ]; then
      pass=$((pass + 1))
    else
      fail=$((fail + 1))
    fi
    k=$((k + 1))
  done
  pos=$end
done

printf '%d passed, %d failed\n' "$pass" "$fail"
if [ "$fail" -eq 0 ]; then exit 0; fi
exit 1
