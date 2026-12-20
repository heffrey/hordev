#!/usr/bin/env bash
# The wave gate. Validates a wave's dispatch prompts, then opens or closes the
# marker that hooks/subagent-guard.sh reads. Open writes nothing unless every
# check passes, so a prompt that fails here never gets an agent.
#
#   check-dispatch.sh check <worktree> <prompt.md>...   validate, change nothing
#   check-dispatch.sh open  <worktree> <prompt.md>...   validate, then write the marker
#   check-dispatch.sh close <worktree>                  remove the marker
#
# Exit 0 clean, 1 problems, 2 usage or a broken install. Bash 3.2 and POSIX only.
set -uo pipefail

TAB=$(printf '\t')
NL=$'\n'

usage() {
  printf 'usage: check-dispatch.sh check|open <worktree> <prompt.md>...\n' >&2
  printf '       check-dispatch.sh close <worktree>\n' >&2
  exit 2
}

[ $# -ge 1 ] || usage
cmd=$1
case "$cmd" in
  check|open) [ $# -ge 3 ] || usage ;;
  close) [ $# -eq 2 ] || usage ;;
  *) usage ;;
esac

# close needs no library, so a broken install can still clear a stale marker.
# Same path as WAVE_MARKER in hooks/lib.sh.
if [ "$cmd" = close ]; then
  wt=$(cd -P "$2" 2>/dev/null && pwd -P) || wt=""
  marker=$wt/.hordev/dispatch/.active
  if [ -z "$wt" ] || [ ! -e "$marker" ]; then
    echo "no wave open"
  elif rm -f "$marker"; then
    echo "wave closed"
  else
    echo "check-dispatch.sh: could not remove $marker" >&2
  fi
  exit 0
fi

# Found from the script's physical location, so a symlinked skill directory works.
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
LIB=$here/../../hooks/lib.sh
CHECK_IDS=$here/../assumption-ledger/check-ids.sh
[ -r "$LIB" ] || { echo "check-dispatch.sh: cannot find hooks/lib.sh at $LIB; the install is broken" >&2; exit 2; }
[ -r "$CHECK_IDS" ] || { echo "check-dispatch.sh: cannot find check-ids.sh at $CHECK_IDS; the install is broken" >&2; exit 2; }
. "$LIB"

WT=$(real_path "$2")
[ -d "$WT" ] || { echo "check-dispatch.sh: no such worktree: $2" >&2; exit 2; }
shift 2
DISP=$(real_path "$WT/.hordev/dispatch")

is_glob() { case "$1" in *[*?]*) return 0 ;; *) return 1 ;; esac; }

# both_own <pattern> <pattern>: the path both cover, printed; exit 1 when none.
# Two different globs are not compared.
both_own() {
  if [ "$1" = "$2" ]; then printf '%s\n' "$1"; return 0; fi
  if ! is_glob "$1" && is_glob "$2"; then
    if printf '%s\n' "$2" | path_matches_surfaces "$1"; then printf '%s\n' "$1"; return 0; fi
  elif is_glob "$1" && ! is_glob "$2"; then
    if printf '%s\n' "$1" | path_matches_surfaces "$2"; then printf '%s\n' "$2"; return 0; fi
  fi
  return 1
}

# worktree_problem <name> <prompt file>: a line when the prompt's WORKTREE line
# is missing or names another directory. Prints nothing when it is right.
worktree_problem() {
  local name=$1 hit line value m t
  hit=$(LC_ALL=C awk '/^WORKTREE:/ { print NR ":" $0; exit }' "$2")
  if [ -z "$hit" ]; then printf '%s:0: no WORKTREE: line\n' "$name"; return 0; fi
  line=${hit%%:*}
  value=${hit#*:}
  value=${value#WORKTREE:}
  # Cut at the first note marker, whichever comes first.
  for m in ' — ' ' -- ' ' (' ' #'; do
    t=${value%%"$m"*}
    [ ${#t} -lt ${#value} ] && value=$t
  done
  value=${value#"${value%%[![:space:]]*}"}
  value=${value%"${value##*[![:space:]]}"}
  value=${value//\`/}
  case "$value" in ?*/) value=${value%/} ;; esac
  if [ -n "$value" ] && [ "$(real_path "$value")" = "$WT" ]; then return 0; fi
  printf '%s:%s: WORKTREE names %s, not %s\n' "$name" "$line" "$value" "$WT"
}

# Problems are kept per class, so all of one kind print together.
P0="" P1="" P2="" P3="" P4=""
ROWS=""          # one line per parsed bullet: index, name, file, pattern, line
MARKER_BODY=""
SURF=0
k=0

for arg in "$@"; do
  k=$((k + 1))
  case "$arg" in
    */*)
      file=$(real_path "$arg")
      if [ "${file%/*}" != "$DISP" ]; then
        P0="$P0$arg:0: prompt is not in .hordev/dispatch/ of this worktree$NL"
        continue
      fi ;;
    *) file=$DISP/$arg ;;
  esac
  if [ ! -f "$file" ]; then
    P0="$P0$arg:0: no such prompt file$NL"
    continue
  fi
  name=${file##*/}
  MARKER_BODY="${MARKER_BODY}prompt $name$NL"

  # Class 1: the OUTPUT grammar.
  while IFS=$TAB read -r kind x y; do
    case "$kind" in
      bad) P1="$P1$name:$x: $y$NL" ;;
      path)
        ROWS="$ROWS$k$TAB$name$TAB$file$TAB$x$TAB$y$NL"
        SURF=$((SURF + 1)) ;;
    esac
  done <<< "$(dispatch_surfaces "$WT" "$file")"

  # Class 3: the WORKTREE line.
  w=$(worktree_problem "$name" "$file")
  [ -n "$w" ] && P3="$P3$w$NL"
done

# Class 2: two prompts in the wave own one path. The later prompt's bullet is reported.
while IFS=$TAB read -r k1 n1 f1 pat1 ln1; do
  [ -n "$k1" ] || continue
  while IFS=$TAB read -r k0 n0 f0 pat0 ln0; do
    [ -n "$k0" ] || continue
    [ "$k0" -lt "$k1" ] || continue
    [ "$f0" = "$f1" ] && continue
    shared=$(both_own "$pat0" "$pat1") || continue
    P2="$P2$n1:$ln1: $n0 and $n1 both own $shared$NL"
  done <<< "$ROWS"
done <<< "$ROWS"

# Class 4: assumption IDs the ledger does not define. Only the missing-ID lines are forwarded.
ids=$(bash "$CHECK_IDS" "$WT/.hordev" 2>/dev/null)
[ $? -le 1 ] || P4=".hordev: check-ids.sh could not read every file; run it to see which$NL"
cited=$(printf '%s\n' "$ids" | LC_ALL=C awk -v d="$WT/.hordev/dispatch/" -v w="$WT/" '
  index($0, " is cited but has no entry in the ledger") == 0 { next }
  index($0, d) == 1 { print substr($0, length(d) + 1); next }
  index($0, w) == 1 { print substr($0, length(w) + 1); next }
  { print }
')
[ -n "$cited" ] && P4="$cited$NL"

PROBLEMS="$P0$P1$P2$P3$P4"
if [ -n "$PROBLEMS" ]; then
  printf '%s' "$PROBLEMS"
  exit 1
fi

if [ "$cmd" = check ]; then
  printf 'wave ok: %d prompts, %d surfaces\n' "$k" "$SURF"
  exit 0
fi

# open: write the marker beside the old one, then rename it into place, so a
# reader never sees half a marker.
TMP="$WT/$WAVE_MARKER.tmp.$$"
{ printf 'session %s\n' "${CLAUDE_CODE_SESSION_ID:--}"; printf '%s' "$MARKER_BODY"; } > "$TMP" 2>/dev/null \
  && mv -f "$TMP" "$WT/$WAVE_MARKER" \
  || { rm -f "$TMP"; echo "check-dispatch.sh: cannot write $WT/$WAVE_MARKER" >&2; exit 2; }
printf 'wave open: %d prompts, %d surfaces\n' "$k" "$SURF"
exit 0
