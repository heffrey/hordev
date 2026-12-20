#!/usr/bin/env bash
# skills/improving-hordev/validate-run-log.sh against real and fixture logs.
set -uo pipefail
. "$(dirname "$0")/lib.sh"

V="${V:-$REPO/skills/improving-hordev/validate-run-log.sh}"
F="$REPO/tests/fixtures/run-logs"
DIAG='prose or pre-0.8 format: no EVENT: lines. Rewrite each entry as EVENT, SKILL, COST, CLASS, RULE in that order, ending with a line of ---. Map WHAT to EVENT, WHERE to SKILL, COST to COST, FIX or LESSON to RULE, and add CLASS from the CLASS vocabulary in SKILL.md.'
assert_eq() { if [ "$2" = "$3" ]; then pass "$1"; else fail "$1" "expected: $3 | got: $2"; fi; }

out=$(bash "$V" "$REPO/.hordev/run-log.md"); status=$?
assert_status "the bootstrap log passes" "$status" 0
assert_contains "and reports it well formed" "$out" "run-log.md: ok, "

out=$(bash "$V" "$F/product-run.md"); status=$?
assert_status "the product-run fixture passes" "$status" 0

out=$(bash "$V" "$F/prose-run.md"); status=$?
assert_status "a prose log fails" "$status" 1
assert_contains "a heading in the preamble is flagged" "$out" "prose-run.md:3: heading in the preamble"
assert_contains "a prose section after a separator is flagged" "$out" "prose-run.md:11: text outside an entry"
assert_contains "a reflection table is flagged" "$out" "prose-run.md:17: text outside an entry"
count=$(printf '%s\n' "$out" | grep -c 'text outside an entry')
assert_status "one problem per prose section, not per line" "$count" 2
assert_not_contains "the one well-formed entry is not flagged" "$out" "prose-run.md:23"

T=$(scratch)

# A log in an invented format never reaches a separator, so it is all preamble.
printf '# Run log\n\n- WHAT: a failure\n  COST: an hour\n  FIX: a rule\n' > "$T/invented.md"
out=$(bash "$V" "$T/invented.md"); status=$?
assert_status "an invented-format log with no separator fails" "$status" 1
assert_eq "it is one diagnosis line, not one line per field" "$out" "$T/invented.md: $DIAG"
assert_not_contains "and it is not reported as ok" "$out" "ok, 0 entries"
printf '# hordev run log\n\nAppend-only. Format defined by `improving-hordev`.\n' > "$T/title-only.md"
out=$(bash "$V" "$T/title-only.md"); status=$?
assert_status "a title and plain text alone still pass" "$status" 0

check() {  # check <name> <log body> <expected substring>
  printf '# log\n\n---\n\n%s' "$2" > "$T/$1.md"
  local o
  o=$(bash "$V" "$T/$1.md"); local s=$?
  assert_status "$1: exits 1" "$s" 1
  assert_contains "$1: says why" "$o" "$3"
}

check missing-class 'EVENT: x
SKILL: horde-qa
COST: one-off
RULE:
---
' "expected CLASS, found RULE"

check unknown-class 'EVENT: x
SKILL: horde-qa
COST: one-off
CLASS: vibes
RULE:
---
' "CLASS vibes is not in the vocabulary"

check bad-cost 'EVENT: x
SKILL: horde-qa
COST: systemic
CLASS: other
RULE:
---
' "COST must be one-off or systemic (N times)"

check wrapped-skill 'EVENT: x
SKILL: horde-qa and
also dispatching-hordes
COST: one-off
CLASS: other
RULE:
---
' "SKILL does not wrap"

check truncated 'EVENT: x
SKILL: horde-qa
---
' "entry stops before COST"

check blank-inside 'EVENT: x

SKILL: horde-qa
COST: one-off
CLASS: other
RULE:
---
' "blank line inside an entry"

check two-in-one 'EVENT: x
SKILL: horde-qa
COST: one-off
CLASS: other
RULE:
EVENT: y
---
' "extra EVENT after RULE"

printf 'EVENT: wraps\nacross lines\nSKILL: horde-qa\nCOST: systemic (2 times)\nCLASS: agent-git\nRULE: also\nwraps\n---\n' > "$T/wraps.md"
out=$(bash "$V" "$T/wraps.md"); status=$?
assert_status "EVENT and RULE may wrap" "$status" 0


# No EVENT: line anywhere, and the log has problems: one diagnosis per log, in place of a line per stray field.
diag() {  # diag <name>: the log at $T/<name>.md gets exactly one line, the diagnosis, and exit 1
  local o s
  o=$(bash "$V" "$T/$1.md"); s=$?
  assert_status "$1: exits 1" "$s" 1
  assert_status "$1: exactly one line" "$(printf '%s\n' "$o" | wc -l | tr -d ' ')" 1
  assert_eq "$1: the line is the diagnosis" "$o" "$T/$1.md: $DIAG"
}

printf '# hordev run log\n\n## Run 2026-01-04\n\n- WHAT: dispatch skipped six of sixteen tasks\n  WHERE: dispatching-hordes\n  COST: systemic (3 times)\n  FIX: list every task before launch\n---\n- WHAT: reconcile ran before the tests did\n  WHERE: reconciling-horde-output\n  COST: an hour\n  LESSON: run the suite first\n---\n' > "$T/old-format.md"
diag old-format

printf '# Run log\n\n## COST: systemic - dispatch covered two thirds of the plan\n\n**What happened.** Ten of sixteen planned tasks were dispatched.\n\n---\n\n## COST: a true claim under the wrong runner\n\nAn agent reported 21/21 passing.\n\n---\n' > "$T/headed-prose.md"
diag headed-prose

printf 'SKILL: horde-qa\nCOST: one-off\nCLASS: other\nRULE: x\n---\nSKILL: horde-qa\nCOST: one-off\nCLASS: other\nRULE: y\n---\n' > "$T/no-event.md"
diag no-event

# One valid entry among prose has an EVENT: line, so today's per-line output stays.
printf '# Run log\n\n## Notes\n\n---\n\nProse after the separator.\n\n---\nEVENT: one valid entry among prose\nSKILL: horde-qa\nCOST: one-off\nCLASS: other\nRULE: x\n---\n' > "$T/mixed.md"
out=$(bash "$V" "$T/mixed.md"); status=$?
assert_status "mixed: exits 1" "$status" 1
assert_contains "mixed: heading line as today" "$out" "mixed.md:3: heading in the preamble; entries are fields, not sections"
assert_contains "mixed: prose line as today" "$out" "mixed.md:7: text outside an entry (prose, heading, or table): Prose after the separator."
assert_not_contains "mixed: no diagnosis" "$out" "no EVENT: lines"

# Nothing to diagnose: an empty log and a title-only log are ok, exit 0.
: > "$T/empty.md"
out=$(bash "$V" "$T/empty.md"); status=$?
assert_status "empty log exits 0" "$status" 0
assert_eq "empty log output" "$out" "$T/empty.md: ok, 0 entries"
printf '# hordev run log\n' > "$T/title-line.md"
out=$(bash "$V" "$T/title-line.md"); status=$?
assert_status "title-only log exits 0" "$status" 0
assert_eq "title-only log output" "$out" "$T/title-line.md: ok, 0 entries"

# Several logs in one call: one diagnosis per bad log, the good log still reported, exit 1.
printf '# Run log\n\nEVENT: fine\nSKILL: horde-qa\nCOST: one-off\nCLASS: other\nRULE: x\n---\n' > "$T/good.md"
out=$(bash "$V" "$T/old-format.md" "$T/good.md" "$T/headed-prose.md"); status=$?
assert_status "three logs exit 1" "$status" 1
assert_status "three logs, three lines" "$(printf '%s\n' "$out" | wc -l | tr -d ' ')" 3
assert_contains "the good log is reported ok" "$out" "$T/good.md: ok, 1 entries"

out=$(bash "$V" 2>&1); status=$?
assert_status "no arguments is a usage error" "$status" 2

rm -rf "$T"
finish
