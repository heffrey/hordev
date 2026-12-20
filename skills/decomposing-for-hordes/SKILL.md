---
name: decomposing-for-hordes
description: Use when turning a TDD into independent tasks that can run in parallel without shared file writes or dependencies
---

# Decomposing for Hordes

Cut a TDD into atomic tasks that run simultaneously without colliding or
evaporating. Parallelism fails when two writers share a write surface or when a
planned task never gets dispatched.

## The unit is a write surface, not a file

Enumerate all five write-surface kinds before cutting:

1. **Files a task writes.** One owner each.
2. **Files a task *creates* and sibling configs whose globs sweep them up.** A
   new toolchain root (`tsconfig`, `eslint`, lockfile, nested package) silently
   breaks sibling configs nobody wrote. Pre-exclude them in Wave 0.
3. **Config, environment, and forced-edit files.**
   - `.env.local`, `docker-compose.yml`, `project.yml` — silent last-writer-wins
     overwrites.
   - **Forced-edit surfaces (3a):** registries (authz maps, route manifests, nav
     lists, barrels), route/page-enumerating tests, or any file naming a string,
     route, or flag the spec changes. Grep for them before cutting; assign each
     to Wave 0, a single task, or `NEEDS FROM ORCHESTRATOR`. A forced-edit file
     owned by one task is named in the prompt of every task that affects it, so
     none touches it by surprise.
   - **Key the grep on the files a task owns.** Beyond strings, routes and
     flags, grep for every test that imports a file the task will write, reads
     its source text, or asserts the exact shape of what it returns. Add each
     hit to that task's verify command, so the agent runs the file's other
     guards.
4. **Live external state.** Databases, dev servers, ports, cloud projects. Two
   tasks running migrations or restarting a server collide with zero shared files.
5. **Your own hands.** If you will edit a file during a wave, you own it and no
   agent gets it.

**A near-miss is a collision.** Two writers where one happened to land last is
luck, not isolation — fix the cut and log it.

## Independence Test

Two tasks can run in parallel iff ALL hold:
- **No shared write surface** across all five kinds above.
- **No ordering dependency** (Task B does not need Task A's output/side effects).
- **Complete inlined input** (agents see no history, no siblings, no live edits).
- **No unowned obligation.** Tasks sharing no file can still depend on each
  other. For each locked interface name who calls it and who wires it to the
  entry point. A task describing another's behavior (copy, docs) runs after it.
  Every feature task names its production entry point; if it does not own that
  file, a later task owns the join. For each pair ask: if both finish
  perfectly, what is left that neither was asked to do? If no task owns the
  join, say so and add a later task that does.

## What Stays With You (Wave 0)

Decide and lock these before Wave 1 dispatches ("locked" means decided, not
user-approved):
- Schema, migrations, and data models.
- Interface contracts (signatures, API paths, event shapes).
- Shared config (env vars, feature flags) and sibling config excludes (Surface 2).
- Anything you intend to edit yourself (Surface 5).
- **Values drawn from one shared pool are assigned, not picked.** Migration
  numbers, ports, table and index names, fixture IDs, ledger IDs: assign each
  in the dispatch prompt or name it so it cannot collide, including values you
  will draw yourself during reconcile.
- **Canonical artifact paths and exact formats** (specs, TDDs, assumptions,
  run log) — inline them in every prompt that reads or writes them.

**Wave 0 is done when it has run, not when it is written.** Before dispatching
Wave 1, load **`overlays/wave-zero-checks.md`** whenever Wave 0 writes
migrations, contract files, shared UI components, allowlists, or registry edits.

## Resolving a Contested Surface

- **Split it** into two files, one owner each.
- **Sequence just those two** into successive waves; keep everything else parallel.
- **Keep it** in Wave 0; no agent touches it.
- **Tightly coupled work is one task.** Pieces that need live back-and-forth to
  agree do not survive a cut: agents cannot talk mid-wave. Give the whole to one
  agent and run the rest of the horde beside it.

## Task Sizing & Waves

- **One clear deliverable**, self-contained, `haiku`-sized (15–30 min equivalent
  for a cheap fast model). Mark bounded-judgment tasks (removals across existing
  files, scaffolding version choices, tone-sensitive copy) for `sonnet`
  (`using-hordev`).
- **Stage waves instead of serializing:** Wave 1 (independent) → wait → Wave 2
  (consumes Wave 1). Never collapse into fully sequential execution.

## The Cut Is a Checklist, Not Memory

Write the task list down, numbered, with owned surfaces — then dispatch strictly
from that list. A plan of 16 tasks dispatched as 10 produces 10 green tasks and
a silently incomplete build.

- Before launching Wave 1, mark every task **dispatched** or **deferred (with
  reason)**. Silence is never a valid status.
- **Sibling-repository tasks** cannot share the primary worktree and are the
  first to evaporate; give them an explicit wave of their own
  (`isolating-horde-workspaces`).

## Worked Example

**Wave 0 (orchestrator):** `PATCH /users/:id` contract, schema columns, root
`tsconfig.json` & `eslint` excludes for the new `admin/**` toolchain root.

| # | Task | Model | Owns |
|---|---|---|---|
| 0 | *(orchestrator)* | opus | root `tsconfig.json`, `eslint.config.mjs`, schema, API contract |
| 1 | Backend route | haiku | `src/routes/users.ts` |
| 2 | Settings form | haiku | `src/components/SettingsForm.tsx` |
| 3 | Timezone list | haiku | `src/utils/timezones.ts` |
| 4 | Theme provider | haiku | `src/context/ThemeContext.tsx` |
| 5 | Admin app | haiku | `admin/**` (new toolchain root → covered by Task 0) |
| 6 | Register route | haiku | `src/app.ts` (wave 2) |

Tasks 1–5 run in one parallel wave; Task 2 imports 3 and 4 without modifying
them. Task 6 runs after, because it wires Task 1's route into the app and no
task in wave 1 was asked to.

## Handoff to `dispatching-hordes`

1. Run the independence test over all five surface kinds.
2. Verify Wave 0 ran cleanly (`overlays/wave-zero-checks.md` if applicable).
3. Confirm every planned task is marked dispatched or deferred with a reason.
4. Set up isolation per `isolating-horde-workspaces` **before** dispatching.
5. Invoke `dispatching-hordes` in the same turn — making the cut is the go signal.

## Log what went wrong

Append to `.hordev/run-log.md` (`improving-hordev` format) whenever a cut
collides on a surface, misses a dependency, drops a planned task, or sizes a
task too big for one agent.

## Battle cry

"Swobu." — *as you command*, when the cut is clean. Once, conversational output
only, never in artifacts, never on bad news (`using-hordev`).
