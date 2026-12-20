---
name: writing-tdds
description: Use when a spec exists in .hordev/specs/ and no TDD exists for it yet, or when horde-qa sends a TDD back for a missed requirement or a weak test
---

# Writing TDDs (Test-Driven Designs)

A TDD is an executable specification written as concrete test cases. Because
hordev has no user approval gate between design and build, **the tests ARE the
specification** — they are the contract every parallel worker compiles against.
Runs on **`sonnet`** (one agent per feature; high judgment leverage).

**Do not ask for user approval.** Decide locally when underdetermined, log in
`.hordev/assumptions.md` (`assumption-ledger`), and move forward.

## Run Mode Calibration

Read `Mode:` at the top of the spec:
- **`explore` mode:** Stay thin (`prototype-first`). Cover the risky,
  load-bearing slice and happy path; do not write tests for deferred edge cases.
- **`ship` mode:** Load `overlays/ship-boundaries.md` alongside this skill and
  enforce its boundary, external-failure, real-DB route, and local-date rules.

## Contracts Do Not Wait for the TDD

Only units with genuinely non-trivial behavior need a TDD. Units needing only
signatures, props, keys, and file ownership go out on a contracts file the
orchestrator writes directly and dispatch immediately — never let a TDD gate a
unit it does not test.

## TDD Artifact

Save to: `.hordev/tdds/<feature-name>.md`

```markdown
# Feature Name — TDD

**Spec:** `.hordev/specs/<feature-name>.md`
**Mode:** `explore` | `ship`

## Scope & Constraints
[2–3 sentences: what is covered, what is out, platform/language constraints,
and any global test setup.]

## Tests

### Unit 1: [Behavior Name]
Given [initial state/inputs]
When [action taken]
Then [observable result]

```<lang>
def test_specific_behavior():
    # setup / act / assert with concrete inputs and expected outputs
```

[3–8 units depending on scope]

## Modules
[One row per file: file, owner, production or fake.]

## Implementation Notes
- Underdetermined choices: "Decided X because Y. See `<TAG>-001`."
- Shared fixtures or test utilities needed across units.
```

## Core Rules: Tests Define Behavior

- **Concrete, runnable, self-contained.** Exact function names, types, inputs,
  and assertions. A `haiku` worker must be able to implement each unit (50–100
  lines) without rereading the spec. If setup needs a paragraph, split the unit.
  Edge cases go in tests, not in Implementation Notes.
- **Every criterion and every surface has a unit.** Each spec success criterion
  gets a named unit. When a value appears on several surfaces (pages, lists,
  emails, exports), assert each surface — testing a shared helper does not cover
  its call sites. Before returning, cross-check criteria and surfaces against
  unit names and add gaps.
- **Every seam has a real side.** Every Protocol has a production implementation
  or a stated deferral. Give each one in the TDD a row in the module table for at
  least one production implementation, or for the deferral. A fake with no real
  sibling is a gap, not a design choice.
- **Dry-run each unit against the Implementation Notes.** Every Given must be
  reachable through the public surface the unit tests; check a Given that sets
  several state fields at once against the notes' reset rules. Every error state
  with a retry affordance names the call the retry makes, and a unit proves that
  call succeeds from the failed state. A Given no call sequence reaches, and a
  "Try again" wired to a no-op after failure, both shipped.
- **Discriminating examples.** Include at least one input where a plausible
  naive/wrong implementation disagrees with the right one. Examples every naive
  rule passes define nothing. A dedupe test counts the work. It asserts the
  duplicate work happened (fetch or call count), not only that the result is
  empty. Then remove the dedupe key and confirm the test goes red: write that
  step into the unit. A result of 0 is also what "nothing was fetched" looks
  like. Filters and scans follow the absence rule below.
- **Safety properties meet a hostile dependency.** A safety property gets a test
  with a misbehaving dependency. The dependency throws, hangs or returns garbage,
  or a scripted model calls the irreversible tool anyway, and the property still
  holds. Name the line of code that enforces it; "the prompt" or "the model will
  decline" is not one.
- **Absence tests must be able to fail.** A "does not change X" unit puts its
  input through the path that is supposed to filter it, never pre-inserts what
  it asserts absent. A unit that scans files for something that must be absent
  asserts that every scanned location contributed a file, and is run once with
  a planted violation: a scan one directory off read nothing and passed.
- **Parallel-safe tests.** Every test runs independently in any order with no
  mutable shared state; move setup into each unit's Given block. A unit that
  races a timeout keeps every reply meant to win at least ten times inside it,
  and never sets one under 100 ms: the horde runs its suites concurrently, and a
  20 ms timeout that passed alone failed there.
- **No mocks where reality is cheap.** Prefer real structures and concrete
  assertions over mock call-count checks. A fake fails the way the real client
  fails. It raises the same exception types (timeout, 429, malformed body). At
  least one error-path test runs against a double that fails as the network does.
  A fake raising a different type makes every error test prove nothing about
  production.
- **Never cite an unwritten assumption.** Append to `.hordev/assumptions.md`
  (using `assumption-ledger`'s exact fields) before referencing `<TAG>-NNN`.

## Conditional Overlay

- In `ship` mode — or for `explore` units whose risky slice is an API route,
  external API call, serialization boundary, time-based state machine, or date
  logic (its calendar-day rule applies with no route or external call) — read
  and apply **`overlays/ship-boundaries.md`**.

## Handoff to `decomposing-for-hordes`

- If you are the orchestrator, invoke `decomposing-for-hordes` in the same turn.
- If you are a dispatched `sonnet` agent, return the TDD path and stop.
- Never pause for user review or approval.

## Example: Pagination TDD (abbreviated)

```markdown
# Pagination — TDD
**Spec:** `.hordev/specs/pagination.md` | **Mode:** `explore`

### Unit 1: Default page returns first 10 items
Given 100 items, When GET /items, Then returns items 0..9
```python
def test_default_page():
    items = [Item(i) for i in range(100)]
    result = list_items(items)
    assert len(result) == 10 and result[0].id == 0
```

### Unit 2: Past-end offset clamps without error
Given 100 items, offset=95, limit=10, When GET /items, Then returns items 95..99
```python
def test_past_end():
    items = [Item(i) for i in range(100)]
    result = list_items(items, offset=95, limit=10)
    assert len(result) == 5 and result[0].id == 95
```
```

## Battle cry

"Dabu." — *I obey*, when the TDD ships to Cut without sign-off. Once,
conversational output only, never in artifacts, never on bad news (`using-hordev`).
