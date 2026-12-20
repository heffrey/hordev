#!/usr/bin/env bash
# Fails when a hordev artifact cites an assumption ID the ledger does not define.
#
#   check-ids.sh [hordev-dir]        default: .hordev
#
# Defined: every "## <ID>: <title>" heading in <hordev-dir>/assumptions.md.
# Cited:   every ID-shaped token (PK-001, A-018) in any other .md under
#          <hordev-dir> -- specs, TDDs, the build plan, and the saved dispatch
#          prompts in dispatch/. The prompts matter most: they are where cited-
#          but-unwritten IDs were actually found, and no spec file mentioned them.
#
# Any cited ID that is not defined fails, including one whose prefix the ledger
# has never seen, since a run's first phantom has exactly that shape. Tokens
# that look like IDs but are not (SHA-256, ISO-8601, CWE-502) are ignored by
# prefix; extend the list with HORDEV_ID_IGNORE="ABC XYZ". Both ends of a range
# (NS-100..NS-199) are skipped: a range allocates IDs to a later writer, and
# its upper end is never meant to exist.
#
# Exit 0 clean, 1 on any phantom, 2 on bad usage or a file it could not read.
# Bash and POSIX tools only.
set -uo pipefail

DIR="${1:-.hordev}"
LEDGER="$DIR/assumptions.md"
IGNORE=" SHA AES RSA ISO RFC CVE CWE UTF TLS SSL HTTP ECMA ES X ${HORDEV_ID_IGNORE:-} "

[ -d "$DIR" ] || { echo "check-ids.sh: no directory $DIR" >&2; exit 2; }

defined=""
[ -r "$LEDGER" ] && defined=$(grep -oE '^## [A-Z][A-Z0-9]*-[0-9]{3,}:' "$LEDGER" | sed -E 's/^## //; s/:$//')

NL=$'\n'

files=$(find "$DIR" -type f -name '*.md' \
  ! -path "$LEDGER" ! -name run-log.md ! -name proposed-amendments.md | sort)

[ -n "$files" ] || { echo "check-ids.sh: no artifacts under $DIR cite anything"; exit 0; }

# A function rather than inline in $(...): bash 3.2 misparses a case pattern's
# closing parenthesis inside command substitution.
find_phantoms() {
  printf '%s\n' "$files" | while IFS= read -r f; do
    # Byte by byte: the slices below can cut a multibyte character in half, and
    # BSD awk aborts on one in a UTF-8 locale, leaving the file half read.
    LC_ALL=C awk -v file="$f" '
      {
        line = $0
        while (match(line, /[A-Z][A-Z0-9]*-[0-9][0-9][0-9]+/)) {
          before = (RSTART > 1) ? substr(line, RSTART - 1, 1) : ""
          after = substr(line, RSTART + RLENGTH, 1)
          tok = substr(line, RSTART, RLENGTH)
          # A range endpoint: "..ID" before, or "..X" after (ID..ID).
          ranged = (RSTART > 2 && substr(line, RSTART - 2, 2) == "..") ||
                   substr(line, RSTART + RLENGTH, 3) ~ /^\.\.[A-Z]/
          if (!ranged && before !~ /[A-Za-z0-9-]/ && after !~ /[A-Za-z0-9-]/) print file ":" NR ": " tok
          line = substr(line, RSTART + RLENGTH)
        }
      }' "$f" || { echo "check-ids.sh: could not read $f" >&2; exit 2; }
  done | while IFS= read -r hit; do
    id=${hit##*: }
    prefix=${id%%-*}
    case "$IGNORE" in *" $prefix "*) continue ;; esac
    case "$NL$defined$NL" in *"$NL$id$NL"*) continue ;; esac
    printf '%s\n' "$hit"
  done
}
phantoms=$(find_phantoms) || exit 2   # pipefail: a file left unread is not a clean file

if [ -n "$phantoms" ]; then
  printf '%s\n' "$phantoms" | sed 's/$/ is cited but has no entry in the ledger/'
  prefix=$(printf '%s\n' "$phantoms" | sed -n '1s/.* \([A-Z][A-Z]*\)-[0-9]*$/\1/p')
  echo "check-ids.sh: if ${prefix:-a prefix}- is not a ledger's (a ticket, a standard), set HORDEV_ID_IGNORE=\"${prefix:-PREFIX}\"" >&2
  n=$(printf '%s\n' "$phantoms" | sed 's/.*: //' | sort -u | grep -c .)
  printf '\n%d assumption ID(s) cited and never written. Write each entry in %s, then re-run.\n' "$n" "$LEDGER"
  exit 1
fi

printf 'ok: every cited assumption ID is in %s\n' "$LEDGER"
exit 0
