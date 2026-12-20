---
name: assumption-ledger
description: Use when logging decisions hordev made without asking the user, or reviewing open assumptions for falsification
---

# Assumption Ledger

hordev skips the user interview, which is only honest if every unanswered
decision becomes a logged, falsifiable assumption. An undocumented guess is a
bug; a logged assumption is a design decision.

## Ledger Format

**File:** `.hordev/assumptions.md` in the project root.

| Field | Required | Content |
|---|---|---|
| ID | yes | `<TAG>-001`, `<TAG>-002` (run-specific prefix so runs never collide; immutable). |
| Decided | yes | What was chosen (terse). |
| Rationale | yes | Why, in one sentence. |
| Rejected | yes | Alternative not chosen (or `None` if genuinely novel). |
| Blast radius | yes | `Tiny`, `Small`, `Medium`, `Large`, or `Existential` + 1 sentence on what changes if wrong. |
| Falsified by | yes | Concrete signal: test name, prototype behavior, or UAT reaction. |
| Status | yes | `open`, `confirmed`, or `falsified`. |

**Example:**

```markdown
## ED-001: Text-first UI, no drag-and-drop

Decided: Command palette and inline text editing; no drag-and-drop gestures.
Rationale: Command-driven flows prototype and test faster than gesture trees.
Rejected: Spreadsheet-style drag-and-drop.
Blast radius: Medium — changing this rebuilds the editing surface.
Falsified by: UAT feedback preferring direct drag manipulation.
Status: open
---
```

## Never Cite an Assumption You Have Not Written

Write the entry in `.hordev/assumptions.md` **before** referencing its ID in any
spec, TDD, or dispatch prompt. Before dispatching any wave, run `check-ids.sh`
from this skill's directory:

```bash
check-ids.sh .hordev      # fails on any cited ID lacking a "## <ID>:" heading
```

It reads every artifact under `.hordev/` except the run log, including the saved
dispatch prompts. A failure means write the missing entries — never delete the
citation. A range written `NS-100..NS-199` allocates IDs and is not checked.
Write ranges that way: "NS-100 to NS-199" reads as two citations.

## What Earns an Entry

**Test:** Would a reasonable user answer differently, and would that change the
build?
- **Log:** product shape, data model, persistence, UX paradigm, auth/security,
  performance trade-offs, deferred scope (`prototype-first`), or deliberate
  resource mitigations (stopped services, shrunk waves).
- **Skip:** button wording, colors, ordinary function/variable names, or
  implementation-equivalent choices. A noisy ledger nobody reads hides real bets.

## Existential Entries Get Announced, Not Asked

An `Existential` entry invalidates the core proposition if wrong. Do not block
to ask — **announce it in one line before dispatching the horde, and keep
building**:

```
Assuming ED-003: this is a CLI, not a web service. Building on that now.
```

**New infrastructure is `Existential` by default.** Adding persistence, user
accounts, a new deployable, or a new vendor is `Existential` unless the entry
explains why it is proportional to the spec's operating context.

## Status Lifecycle

- **`open`**: live decision; surfaced at run end, targeted by `horde-qa`.
  An entry that hands work to QA is listed in the QA plan by ID. The plan is the
  list of entries to attack in the `horde-qa` dispatch prompt, and you copy the
  ID there when you write the entry. "QA should attack it directly" in a status
  line is lost if the stage is skipped or delayed.
- **`confirmed`**: verified by tests, prototype, or UAT; keep for audit trail.
- **`falsified`**: proven wrong. Never patch around it — if blast radius is
  `Large` or `Existential`, return to `rapid-spec` and replan; if small, update
  the ledger and fix forward.

## Ownership & Surfacing

- **Write:** `rapid-spec` logs product/architecture choices; `writing-tdds`
  refines them; `dispatching-hordes` inlines relevant IDs into worker prompts.
- **Read:** fresh-context `horde-qa` audits open `Medium`+ entries and lists all
  open assumptions in the final report, highest blast radius first:

```markdown
## Assumptions Made

**Existential / Large blast radius:**
- ED-001: Text-first UI, no drag-and-drop [open]

**Medium / Small:**
- ED-002: Fetch on demand, no cache [open]

Reply with any ID (e.g. "ED-001 is wrong") to revise.
```

## Battle cry

"Work, work." — when logging a unilateral decision. Falsified assumptions with
real blast radius get zero flavor. Once, conversational output only, never in
artifacts (`using-hordev`).
