#!/usr/bin/env bash
# Runs every tests/*.test.sh and exits nonzero if any fails. The files share no
# state, so they run at once; their output is printed in order at the end.
#
#   tests/run.sh              all tests
#   tests/run.sh reflect      only files whose name contains "reflect"
set -uo pipefail

cd "$(dirname "$0")"
OUT=$(mktemp -d "${TMPDIR:-/tmp}/hordev-test.XXXXXX") || exit 1
trap 'rm -rf "$OUT"' EXIT

ran=0
for t in *.test.sh; do
  case "$t" in *"${1:-}"*) ;; *) continue ;; esac
  ran=$((ran + 1))
  { bash "$t" > "$OUT/$t" 2>&1; echo $? > "$OUT/$t.status"; } &
done
wait
[ "$ran" -gt 0 ] || { printf 'no test file matches "%s"\n' "$1"; exit 1; }

status=0
for t in *.test.sh; do
  [ -f "$OUT/$t" ] || continue
  printf '%s\n' "$t"
  cat "$OUT/$t"
  # A file that died before reporting a status failed.
  if [ "$(cat "$OUT/$t.status" 2>/dev/null)" != 0 ]; then
    status=1
    printf '  %s failed\n' "$t"
  fi
done

if [ "$status" -eq 0 ]; then printf 'all tests passed\n'; else printf 'tests failed\n'; fi
exit "$status"
