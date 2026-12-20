#!/usr/bin/env bash
# The wave gate. Validates a wave's dispatch prompts, then opens or closes the
# marker that hooks/subagent-guard.sh reads. Open writes nothing unless every
# check passes, so a prompt that fails here never gets an agent.
#
#   check-dispatch.sh check <worktree> <prompt.md>...   validate, change nothing
#   check-dispatch.sh open  <worktree> <prompt.md>...   validate, then write the marker
#   check-dispatch.sh close <worktree>                  remove the marker
#
# When they pass, check and open print what each prompt may write, and every path
# the prompt names in a later list that it may not. A file missing from the first is
# one the guard will refuse its agent.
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

# overlaps: rows on stdin, as ROWS holds them. A line for each path that two
# prompts own; the later prompt's bullet is the one reported. Two different globs
# are not compared. One awk for the whole wave: a process per pair of paths took
# 37 seconds on 20 prompts of 12 files.
overlaps() {
  awk -F '\t' "$PATTERN_AWK"'
    {
      n++; k[n] = $1 + 0; name[n] = $2; file[n] = $3; pat[n] = $4
      glob[n] = ($4 ~ /[*?]/)
      if (glob[n]) re[n] = to_re($4)
      for (i = 1; i < n && k[i] < k[n]; i++) {
        if (file[i] == file[n]) continue
        both = ""
        if (pat[i] == pat[n]) both = pat[n]
        else if (glob[i] && !glob[n]) { if (pat[n] ~ re[i]) both = pat[n] }
        else if (glob[n] && !glob[i]) { if (pat[i] ~ re[n]) both = pat[i] }
        if (both != "") printf "%s:%s: %s and %s both own %s\n", $2, $5, name[i], $2, both
      }
    }
  '
}

# owned: what each prompt of a valid wave may write, and below it the paths it names
# outside OUTPUT that no pattern of its own covers.
owned() {
  { printf '%s' "$NAMES"; echo =; printf '%s' "$ROWS"; echo =; printf '%s' "$OTHERS"; } | awk -F '\t' "$PATTERN_AWK"'
    $0 == "=" { part++; next }
    !part { n++; name[$1] = $2; next }
    part == 1 { may[$1] = may[$1] (may[$1] == "" ? "" : ", ") $4; pat[$1, ++np[$1]] = to_re($4); next }
    {
      if (seen[$1, $2]++) next
      for (i = 1; i <= np[$1]; i++) if ($2 ~ pat[$1, i]) next
      not_[$1] = not_[$1] (not_[$1] == "" ? "" : ", ") $2 " (line " $3 ")"
    }
    END {
      for (k = 1; k <= n; k++) {
        printf "  %s may write %s\n", name[k], may[k]
        if (not_[k] != "") printf "    not %s: named outside OUTPUT\n", not_[k]
      }
    }
  '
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
OTHERS=""        # one line per path named outside OUTPUT: index, path, line
NAMES=""         # one line per prompt: index, name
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
  NAMES="$NAMES$k$TAB$name$NL"

  # Class 1: the OUTPUT grammar.
  while IFS=$TAB read -r kind x y; do
    case "$kind" in
      bad) P1="$P1$name:$x: $y$NL" ;;
      other) OTHERS="$OTHERS$k$TAB$x$TAB$y$NL" ;;
      path)
        # Seen only on disk: as written, neither would match the file it means.
        case "$x" in
          */'**') [ ! -f "$WT/${x%/\*\*}" ] || P1="$P1$name:$y: a file, not a folder: ${x%/\*\*}$NL" ;;
          *) [ ! -d "$WT/$x" ] || P1="$P1$name:$y: a folder; write $x/ for everything in it$NL" ;;
        esac
        ROWS="$ROWS$k$TAB$name$TAB$file$TAB$x$TAB$y$NL"
        SURF=$((SURF + 1)) ;;
    esac
  done <<< "$(dispatch_surfaces "$WT" "$file")"

  # Class 3: the WORKTREE line.
  w=$(worktree_problem "$name" "$file")
  [ -n "$w" ] && P3="$P3$w$NL"
done

# Class 2: two prompts in the wave own one path.
P2=$(printf '%s' "$ROWS" | overlaps)
[ -n "$P2" ] && P2="$P2$NL"

# Class 4: assumption IDs the ledger does not define. Only the missing-ID lines are forwarded.
ids=$(bash "$CHECK_IDS" "$WT/.hordev" 2>/dev/null)
[ $? -le 1 ] || P4=".hordev: check-ids.sh could not read every file; run it to see which$NL"
cited=$(printf '%s\n' "$ids" | LC_ALL=C awk -v d="$WT/.hordev/dispatch/" -v w="$WT/" '
  index($0, " is cited but has no entry in the ledger") == 0 { next }
  index($0, d) == 1 { print substr($0, length(d) + 1); next }
  index($0, w) == 1 { print substr($0, length(w) + 1); next }
  { print }
')
if [ -n "$cited" ]; then
  P4="$cited$NL"
  prefix=$(printf '%s\n' "$cited" | sed -n '1s/.* \([A-Z][A-Z]*\)-[0-9]* is cited but.*/\1/p')
  echo "check-dispatch.sh: if ${prefix:-a prefix}- is not a ledger's (a ticket, a standard), set HORDEV_ID_IGNORE=\"${prefix:-PREFIX}\"" >&2
fi

PROBLEMS="$P0$P1$P2$P3$P4"
if [ -n "$PROBLEMS" ]; then
  printf '%s' "$PROBLEMS"
  exit 1
fi

if [ "$cmd" = check ]; then
  printf 'wave ok: %d prompts, %d surfaces\n' "$k" "$SURF"
  owned
  exit 0
fi

# open: write the marker beside the old one, then rename it into place, so a
# reader never sees half a marker.
TMP="$WT/$WAVE_MARKER.tmp.$$"
{ printf 'session %s\n' "${CLAUDE_CODE_SESSION_ID:--}"; printf '%s' "$MARKER_BODY"; } > "$TMP" 2>/dev/null \
  && mv -f "$TMP" "$WT/$WAVE_MARKER" \
  || { rm -f "$TMP"; echo "check-dispatch.sh: cannot write $WT/$WAVE_MARKER" >&2; exit 2; }
printf 'wave open: %d prompts, %d surfaces\n' "$k" "$SURF"
owned
exit 0
