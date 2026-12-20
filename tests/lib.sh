# Shared helpers for tests/*.test.sh. Sourced, not executed.
#
# Tests build fixture directories under a fresh temp dir and run the real
# scripts against them. Hooks and scripts depend on nothing but bash; tests may
# use jq to check JSON when it is installed, and say so when it is not.

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
FAILS=0

# Every scratch directory of a test file lives in one root, removed when it exits.
SCRATCH_ROOT=$(mktemp -d "${TMPDIR:-/tmp}/hordev-test.XXXXXX") || exit 1
trap 'chmod -R u+rwx "$SCRATCH_ROOT" 2>/dev/null; rm -rf "$SCRATCH_ROOT"' EXIT
scratch() { mktemp -d "$SCRATCH_ROOT/XXXXXX"; }

pass() { printf '  ok    %s\n' "$1"; }
fail() { printf '  FAIL  %s\n' "$1"; [ $# -gt 1 ] && printf '        %s\n' "$2"; FAILS=$((FAILS + 1)); }

assert_empty() {
  if [ -z "$2" ]; then pass "$1"; else fail "$1" "expected no output, got: $2"; fi
}

assert_contains() {
  case "$2" in
    *"$3"*) pass "$1" ;;
    *) fail "$1" "expected to contain: $3 | got: $2" ;;
  esac
}

assert_not_contains() {
  case "$2" in
    *"$3"*) fail "$1" "expected not to contain: $3 | got: $2" ;;
    *) pass "$1" ;;
  esac
}

assert_status() {
  if [ "$2" = "$3" ]; then pass "$1"; else fail "$1" "expected exit $3, got $2"; fi
}

assert_json() {
  if ! command -v jq >/dev/null 2>&1; then
    printf '  skip  %s (jq not installed)\n' "$1"
    return
  fi
  if printf '%s' "$2" | jq -e . >/dev/null 2>&1; then pass "$1"; else fail "$1" "not valid JSON: $2"; fi
}

# cheap <name> <seconds> <command>...: runs the command in this shell, and fails if it
# and its children used more CPU time than that. A limit on the clock failed in CI:
# every test file runs at once, and a small machine starves some of them.
cheap() {
  local TIMEFORMAT='%U %S' name=$1 max=$2 log; shift 2
  log=$(mktemp "$SCRATCH_ROOT/XXXXXX")
  { time "$@"; } 2> "$log"
  if tail -n 1 "$log" | tr , . | LC_ALL=C awk -v max="$max" '{ used = $1 + $2 } END { exit !(NR && used <= max) }'; then
    pass "$name"
  else
    fail "$name" "seconds of CPU time, user and system: $(tail -n 1 "$log")"
  fi
}

finish() {
  if [ "$FAILS" -eq 0 ]; then exit 0; fi
  printf '  %d failure(s)\n' "$FAILS"
  exit 1
}
