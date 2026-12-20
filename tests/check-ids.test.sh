#!/usr/bin/env bash
# skills/assumption-ledger/check-ids.sh against fixture .hordev directories.
set -uo pipefail
. "$(dirname "$0")/lib.sh"

C="$REPO/skills/assumption-ledger/check-ids.sh"

ledger_entry() {  # ledger_entry <ID> <title>
  printf '## %s: %s\n\nDecided: x\n\nRationale: x\n\nRejected: x\n\nBlast radius: Small\n\nFalsified by: x\n\nStatus: open\n\n---\n\n' "$1" "$2"
}

# The shape the product run actually had: the spec cites only written IDs, and
# the phantom lives in a dispatch prompt.
T=$(scratch)
H="$T/.hordev"
mkdir -p "$H/specs" "$H/dispatch"
{ ledger_entry A-017 "sign-in gates messaging"; ledger_entry A-019 "messaging ships"; } > "$H/assumptions.md"
printf '# Spec\n\nSee A-017 and A-019.\n' > "$H/specs/coach.md"
printf 'TASK: build portal\n\nOPEN ASSUMPTIONS (do not contradict):\n- A-020: No payments and no commission in v1.\n' > "$H/dispatch/build-portal.md"

# A spec-only check would have called this ledger clean.
mv "$H/dispatch" "$T/dispatch.aside"
out=$(bash "$C" "$H"); status=$?
assert_status "specs alone look clean (the gap saved prompts close)" "$status" 0
mv "$T/dispatch.aside" "$H/dispatch"

out=$(bash "$C" "$H"); status=$?
assert_status "a saved dispatch prompt citing an unwritten ID fails" "$status" 1
assert_contains "and names the file, line and ID" "$out" "dispatch/build-portal.md:4: A-020 is cited but has no entry"

ledger_entry A-020 "no payments in v1" >> "$H/assumptions.md"
out=$(bash "$C" "$H"); status=$?
assert_status "the same prompt passes once the entry is written" "$status" 0

# A run's first phantom has a prefix the ledger has never seen.
printf 'Per PK-001, passkeys only.\n' > "$H/specs/passkeys.md"
out=$(bash "$C" "$H"); status=$?
assert_status "a phantom with an unseen prefix still fails" "$status" 1
assert_contains "and is named" "$out" "PK-001"
rm "$H/specs/passkeys.md"

# Things that look like IDs and are not.
printf 'Hash with SHA-256, dates as ISO-8601, see RFC-822 and CVE-2024-1234.\nModel claude-opus-5 and X-123 header. Not a match: A-01, AB-12x, lower-001.\n' > "$H/specs/noise.md"
out=$(bash "$C" "$H"); status=$?
assert_status "hashes, standards and short numbers are not citations" "$status" 0

# A weakness class cited from a security spec is a standard, not a decision.
printf 'Deserialization is CWE-502.\n' > "$H/specs/security.md"
out=$(bash "$C" "$H"); status=$?
assert_status "a CWE weakness id is not a citation" "$status" 0
rm "$H/specs/security.md"

# A range allocates IDs to a later writer; neither end is a citation. Dispatch
# prompts that gave each spec writer "NS-100..NS-199" failed the gate.
printf 'Write your entries in NS-100..NS-199.\n' > "$H/dispatch/spec-writer.md"
out=$(bash "$C" "$H"); status=$?
assert_status "both ends of an ID range are allocations, not citations" "$status" 0
printf 'Write your entries in NS-100..NS-199, building on NS-007.\n' > "$H/dispatch/spec-writer.md"
out=$(bash "$C" "$H"); status=$?
assert_status "an ID beside a range is still a citation" "$status" 1
assert_contains "and is named" "$out" "NS-007"
rm "$H/dispatch/spec-writer.md"

# BSD awk aborts when a slice of the line cuts a multibyte character in half,
# and the rest of that file then goes unread. The arrow sits two bytes after an
# ID; the phantom is further down.
printf 'Only that value (A-017) \342\206\222 silent.\n\342\200\234A-019\342\200\235 too.\nPer A-777, no.\n' > "$H/specs/arrows.md"
out=$(bash "$C" "$H" 2>&1); status=$?
assert_status "a phantom below an ID beside a multibyte character still fails" "$status" 1
assert_contains "and is named" "$out" "arrows.md:3: A-777"
assert_not_contains "with no complaint from awk" "$out" "multibyte"
rm "$H/specs/arrows.md"

# A file awk could not read is not a clean file. The stub fails on one file that
# is neither the first nor the last.
S=$(scratch)
printf 'No IDs here.\n' > "$H/specs/middle.md"
printf '#!/bin/sh\ncase "$*" in *middle.md*) exit 2 ;; esac\nexec "%s" "$@"\n' "$(command -v awk)" > "$S/awk"
chmod +x "$S/awk"
out=$(PATH="$S:$PATH" bash "$C" "$H" 2>&1); status=$?
assert_status "a file awk gave up on fails the check" "$status" 2
assert_contains "and is named" "$out" "specs/middle.md"
assert_not_contains "and the ledger is not called ok" "$out" "ok:"
rm -rf "$S" "$H/specs/middle.md"

printf 'The ZZ-900 widget.\n' >> "$H/specs/noise.md"
assert_contains "a failure says how to skip a prefix that is not a ledger's" "$(bash "$C" "$H" 2>&1 >/dev/null)" 'HORDEV_ID_IGNORE="ZZ"'
out=$(HORDEV_ID_IGNORE="ZZ" bash "$C" "$H"); status=$?
assert_status "HORDEV_ID_IGNORE extends the ignore list" "$status" 0

# The ledger was once piped into grep -q, which stops at the first match. The writer
# then failed, pipefail took that for "not found", and a defined ID was reported as
# missing: in 1 run of 100 on a busy machine, in every run on a ledger too long for
# one pipe.
L=$(scratch); mkdir "$L/specs"
awk 'BEGIN { for (i = 1; i <= 12000; i++) printf "## BG-%05d: x\n", i }' > "$L/assumptions.md"
printf 'See BG-00001.\n' > "$L/specs/a.md"
out=$(bash "$C" "$L" 2>&1); status=$?
assert_status "an ID at the top of a long ledger is found" "$status" 0
rm -rf "$L"

# The run log and proposals may name IDs freely; they are not decisions.
printf 'EVENT: A-099 was cited and never written.\n' > "$H/run-log.md"
out=$(HORDEV_ID_IGNORE="ZZ" bash "$C" "$H"); status=$?
assert_status "run-log.md is not scanned for citations" "$status" 0

out=$(bash "$C" "$T/nope" 2>&1); status=$?
assert_status "a missing directory is a usage error" "$status" 2

rm -rf "$T"
finish
