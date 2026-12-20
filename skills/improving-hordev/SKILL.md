---
name: improving-hordev
description: Use when a run has ended badly or surprisingly, when the same failure has appeared more than once, when .hordev/run-log.md has grown since the last reflection, or when asked to make hordev itself better
---

# improving-hordev

hordev fails visibly so it can fix itself. This skill defines the run-log
format, counts failures across projects by class, and proposes the smallest
targeted change when a failure repeats.

## The run log format

File: `.hordev/run-log.md` (append-only). Five fields in exact order, separated
by `---`. Only `EVENT` and `RULE` may wrap onto continuation lines. Never write
headings, prose sections, or tables between entries.

```
EVENT: <what happened; specific, 1-2 sentences>
SKILL: <skill in play>
COST: <one-off | systemic (N times)>
CLASS: <one class from the vocabulary below>
RULE: <rule that would prevent it, or blank if none yet identified>
---
```

### CLASS vocabulary

| Class | Use when |
|---|---|
| `agent-git` | An agent ran git, or who commits was left unstated. |
| `format-drift` | An artifact broke the format its owner skill defines, or cited something never written. |
| `budget-overrun` | An artifact came back past its length or scope budget. |
| `green-but-broken` | Every check passed and the real path did not work. |
| `write-collision` | Two writers touched one write surface. |
| `dispatch-gap` | Planned work was never dispatched, or went out missing what it needed. |
| `spec-misread` | The spec aimed at the wrong target, and everything downstream agreed with it. |
| `duplicate-rule` | Two skills state one rule, and the copies drift. |
| `resource` | Memory, ports, disk, or another machine limit broke the run. |
| `tdd-defect` | A TDD unit is unreachable, racy, or aimed at the wrong shape as written, so a correct implementation cannot pass it, passes only sometimes, or passes only by changing production. |
| `unchecked-fact` | A checkable fact (an API's shape or contract, a symbol's name, a payload) was asserted from memory, and the tests built on it agreed. |
| `other` | None fits. Say why in EVENT. Three alike earn a new class here. |

An entry that fits two classes is usually two entries. Pick one class for each.

### Example entries

```
EVENT: Dispatched agent returned pseudo-code instead of implementation.
SKILL: dispatching-hordes
COST: one-off
CLASS: dispatch-gap
RULE:
---

EVENT: Two agents wrote to same file without coordination; reconciliation 2h.
SKILL: decomposing-for-hordes
COST: systemic (3 times)
CLASS: write-collision
RULE: Assign file ownership explicitly in task context.
---
```

Log every re-dispatch, however cheap. Log every reconciliation over 15 minutes
and every performance miss (the spec said X, the real thing is 10x slower). Log
other failures costing more than 5 minutes: wrong output form, write collisions,
escaped QA defects, falsified assumptions, recurring seam bugs. Skip typos and
risks the spec accepts.

Validate after every append. Run `validate-run-log.sh` (in this skill's
directory, beside `tally-classes.sh`) on the log and fix what it prints before
the next stage. The Stop hook is too late: by then the
entries are written and the run is over.

## Amendment bar: REPEAT, not once

**Change hordev on repeated failure only.** Count by `CLASS` across every run
log indexed in `~/.claude/hordev/runs.md` (maintained by `hooks/reflect.sh`):

1. Run `validate-run-log.sh` on every log first. Report malformed entries at the
   top of the proposal (they earn a `format-drift` entry) and classify them by
   reading so they still reach the tally.
2. Run `tally-classes.sh` (deduplicates worktree copies by `EVENT` text):
   - **One-off (1):** Log only; propose nothing.
   - **Systemic (2):** Propose one targeted rule or check.
   - **Recurring (3+ or >4h cumulative):** Schedule a skill rewrite or move the
     invariant into a deterministic hook.

## Where each proposed amendment goes (three targets)

Before drafting text, classify the fix so core skills never bloat past 200 lines:

| Target | When to route here | Example |
|---|---|---|
| **Core `SKILL.md`** | Universal orchestration rule applying to every stack and repo. Must keep `SKILL.md` ≤200 lines (tighten or rewrite instead of appending past budget). | Verbatim request audit; fresh-context QA. |
| **Stack overlay (`skills/<name>/overlays/<stack>.md`)** | Failure specific to a framework, runtime, OS, or platform (web/Playwright, React Native, Prisma, iOS signing, macOS headroom). | React Native `flex: 1` traps; `@db.Date` timezone checks. |
| **Deterministic hook (`hooks/`)** | Mechanical prohibition or format check that prose failed to stop twice (`agent-git`, `write-collision`, `format-drift`, stubs). | Blocking `git stash` in `PreToolUse` instead of repeating "DO NOT" in prose. |

## When reflection goes dormant

**Converged** means, over the 10 most recent distinct indexed logs across ≥3
projects: every entry is well formed and classified, and no class hits the
recurring bar (3+). `hooks/reflect.sh` announces dormancy once and stops
blocking while continuing to index logs; it wakes automatically if a class
recurs. Override with `HORDEV_REFLECT=on|off`, `HORDEV_CONVERGE_RUNS`,
`HORDEV_CONVERGE_PROJECTS`.

## Symptom-to-skill map

| Symptom | Likely Culprit | Root Cause |
|---|---|---|
| Agents return plans/stubs | `dispatching-hordes` / `hooks/` | Output contract or `SubagentStop` gate weak |
| Tasks collide on a write surface | `decomposing-for-hordes` / `hooks/` | Missing surface cut or `OUTPUT` declaration |
| Seam defects at merge | `decomposing-for-hordes` + `horde-qa` | Loose interface contracts; weak runtime check |
| Scope creep / misread | `rapid-spec` | Spec misread verbatim request or skipped delta check |
| Same bug across 2 agents / green-but-broken | `writing-tdds` + `horde-qa` | Weak TDD examples or missing Step 3/overlay check |

## Two jobs, two owners

- **Analyse and propose (Reflect `sonnet` agent):** validate, tally, classify
  target (`SKILL.md` / `overlays/` / `hooks/`), and append proposals to
  `~/.claude/hordev/proposed-amendments.md`. Touches **no** skill file. Returning
  "nothing repeated; no amendment earned" is success.
- **Amend and commit (orchestrator only):** review proposals, apply to the
  hordev clone in git, run `tests/run.sh`, and release via `scripts/version.sh`.
  Hand a change to a skill's structure to writing-hordev-skills. That means a
  split, a merge, a moved section or a rewritten trigger. A one-sentence rule you
  apply yourself.
  Never edit the plugin cache. The next update overwrites it. With no clone of
  hordev, leave the proposal in the proposals file and tell the user it is
  there. A committed amendment does not reach the running session, which loads
  from the cache.

Proposal format in `~/.claude/hordev/proposed-amendments.md` (`$HORDEV_HOME` if
set; check for an existing matching proposal and append to `Observed` rather
than duplicating):

```
## <skill-name> — <symptom> (<project path>, <date>)

Target: <SKILL.md | overlays/<stack>.md | hooks/<hook>.sh>
Observed: <what happened and run-log entries showing the repeat>
Rule to add: <exact text or check to insert, and where>
```

## Guardrails against runaway self-modification

- **No mid-run edits.** Finish the run, log honestly, amend next cycle.
- **No subagent edits.** Only the orchestrator modifies skills or hooks.
- **Version control only.** All amendments live in git and pass `tests/run.sh`.
- **Proposals live at the user level, never in a project.** Always write to
  `~/.claude/hordev/proposed-amendments.md` (`tests/amendments-location.test.sh`
  enforces this).
- **No skill bloat.** Never push a `SKILL.md` past 200 lines; route stack rules
  to `overlays/` or mechanical rules to `hooks/`.

## Battle cry

"Strength and honor." — only when an amendment lands in git and makes hordev
stronger. Once, conversational output only, never on bad news (`using-hordev`).
