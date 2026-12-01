---
name: decomposing-for-hordes
description: Use when turning a TDD into independent tasks that can run in parallel without shared file writes or dependencies
---

# Decomposing for Hordes

Cut a TDD into atomic tasks that can run simultaneously. Parallelism fails when two
tasks touch the same thing, or when a task you planned never goes out at all. This
skill teaches what "the same thing" actually means, and how to check the cut was
delivered whole.

## The unit is a write surface, not a file

The obvious rule — "assign every file to one task" — is where this skill used to
stop, and it is why every collision that matters slipped past it. A file is only
the commonest kind of write surface. Enumerate all five before you cut:

**1. Files a task writes.** The easy case. One owner each.

**2. Files a task *creates*, and everything that then matches them.** A task adding
a new toolchain root — a second app, a nested package, anything with its own
`tsconfig`, `eslint` config or lockfile — silently changes every sibling config
whose glob now sweeps it up. The new directory has an owner. *The existing configs
it breaks do not.* Nobody wrote them, so nobody checked them, and the failure
surfaces as dozens of errors in an app nobody touched.

**3. Config and environment files, which are shared state wearing a file's clothes.**
An `.env.local`, a `docker-compose.yml`, a `project.yml`. Two writers here do not
merge badly — one silently replaces the other's working state, and the product keeps
running while showing the wrong thing.

**3a. Files outside every task's OUTPUT that a task's change forces edits in.**
These are shared files too. They include:
- registries that a new route, page or permission must appear in: an authz map, a route manifest, a nav list, a barrel file;
- every test, e2e spec, inventory entry or storyboard that mentions a label, route, copy string or required field the task renames or tightens;
- anything that mentions a feature the task turns off, gates, defaults differently or removes.

Before cutting, grep the repo for tests that enumerate routes or pages, and for the user-visible strings, routes and flag names the spec changes. Each file you find must be one of these:
- yours in Wave 0, pre-registered or updated from the contract;
- owned by exactly one task, and named in the prompt of every task that affects it;
- listed in each affecting task's prompt under "Needs from orchestrator", with time reserved for you to make the edit.

A flag that defaults to off broke 7 unit tests, two e2e specs and an inventory entry, none of them in its task's OUTPUT. All of it was predictable from one grep for the feature's tab name.

**4. Live external state.** A database, a running dev server, a port, a cloud
project. Two tasks that both run migrations, or both restart a server, or both
`db reset`, are colliding even though they share no file.

**5. Your own hands.** You are a writer. Ownership gets reasoned about
agent-versus-agent, so an orchestrator who assigns a file and then edits it too is
the collision nobody is looking for. If you will touch it during the wave, you own
it and no agent gets it — otherwise the agent reports your edits as mysterious
changes appearing under it, and is right to.

**A near-miss is a collision.** Two writers where one happened to land last is luck,
not isolation. Count it, fix the cut, and log it — especially on a config file,
where the loser's version can replace a working backend with fixtures and nothing
looks broken.

## Independence Test

Two tasks can run in parallel if ALL of these hold:

- **No shared write surface.** All five kinds above, not just files.
- **No ordering dependency.** Task B does not need Task A's output or side effects.
- **Input is complete.** Both have all required context inlined in the prompt.
  Neither depends on inherited conversation history or another agent's unfinished
  changes, even when the runtime allows them to see or message each other.

## What Stays With You

Decide these before dispatch; every parallel task compiles against them:

- **Schema and data model.** Define once, implement against it in parallel.
- **Interface contracts.** Function signatures, API paths, event shapes.
- **Shared configuration.** Env vars, feature flags, runtime settings.
- **Any config a new task will newly match** (surface 2 above).
- **Anything you intend to edit yourself** (surface 5).
- **Artifact paths and formats.** Shared artifacts — spec files under `.hordev/specs/`,
  TDD files, `.hordev/run-log.md`, assumption entries — are interfaces, not
  incidentals. Fix the canonical path and inline the exact format in every agent
  prompt that reads or writes one. An agent that invents a format for a shared
  artifact was not shown it.

"Locked" means decided, not blessed. There is no approval gate here.

## Resolving a contested surface

**Split it.** Separate concerns into two files, one owner each.

**Sequence just those two.** Everything else stays parallel; those two run in
successive waves.

**Keep it.** It becomes yours, and no agent gets it.

## Task Sizing

- **One clear deliverable.** "Write the API endpoint", not "write backend and frontend".
- **Self-contained.** All necessary context inlined; inherited history is optional.
- **Volume-sized.** 15–30 minutes for a cheap fast model. Deeper reasoning folds into
  orchestration.

## Waves

When Task B genuinely needs Task A's output, stage rather than serialise:

**Wave 1 (parallel):** A, C, D. **Wave 2 (parallel):** B (uses A), E.

Wait for Wave 1 to land before Wave 2. Waves preserve the parallelism that exists;
falling back to fully sequential throws it away.

## The cut is a checklist, not a description

**Write the task list down, numbered, with owned surfaces — then dispatch off that
list, not off your memory of it.**

This is the failure that hides best. A plan of sixteen tasks dispatched as ten
produces ten green tasks, a building tree, and a passing suite. It looks exactly
like a finished run. Nothing downstream asks "was anything never sent out" —
reconciliation checks what came back.

Two rules:

- Before the first agent goes out, mark every task **dispatched** or **deferred with
  a reason**. "Later" is a reason; silence is not.
- Tasks in a different repository are the ones most likely to evaporate. They cannot
  share the worktree, so they get mentally filed as separate work and never
  re-surface. Give them a wave of their own rather than a footnote.

## Worked Example: settings page + a new admin app

**Orchestrator decides:** `PATCH /users/:id` with `{ timezone, theme }`; columns
`users.timezone`, `users.theme`; and — because task 5 creates a new toolchain root —
the root `tsconfig` and `eslint` excludes, which are **yours**, in Wave 0.

| # | Task | Owns |
|---|---|---|
| 0 | *(you)* | root `tsconfig.json`, `eslint.config.mjs`, the API contract, the schema |
| 1 | Backend route | `src/routes/users.ts` |
| 2 | Settings form | `src/components/SettingsForm.tsx` |
| 3 | Timezone list | `src/utils/timezones.ts` |
| 4 | Theme provider | `src/context/ThemeContext.tsx` |
| 5 | Admin app | `admin/**` — new toolchain root, hence task 0 |

1–5 are independent and run within the available agent slots. Task 2 imports 3 and 4 without modifying them. Task 5 would have
broken 1–4's typecheck if task 0 had not existed.

## Wave 0 is done when it has run, not when it is written

What you write before dispatch (schema, migrations, contract files, shared
components, the formats you prescribe) is the
input every task compiles against, so it gets the checks the tasks will get,
before they go out:

- **Apply every new migration to a scratch database.** A migration generated
  with `npx prisma migrate diff ... > migration.sql` captured npx's echoed
  command as its first line; both migrations failed on a real database while
  every unit test passed, and the tasks built on them were already done.
- **Run the production build once with the contract files in place.** A shared
  label file imported the full ORM client and was imported by a client
  component; typecheck and tests were green and the build failed.
- **Never send a generator's output through npx and a shell `>`.** Use the
  tool's own output flag or its silent mode, then read the file's first lines.
- **Render every shared component the cut names, once, before dispatch.** When
  tasks will adopt components from a shared wrapper or design-system module
  you own, mount each one in the test renderer without the app's providers,
  run the accessibility check on it, and fix what fails in the wrapper first.
  A missing provider or an unlabelled control found by three agents became
  three different workarounds, none of which they could fix at the source.
- **Measure before prescribing a format.** When a brief prescribes an
  allowlist, baseline, snapshot or budget format for violations or coverage,
  run the check once on the real pages and size the format to the count it
  finds. A per-element allowlist designed blind met 1278 elements on the first
  run, after the track was already briefed.

Only then dispatch the wave that depends on it.

## Handoff to `dispatching-hordes`

- Run the independence test over all five surface kinds.
- Confirm every planned task is dispatched or deferred with a reason.
- **Set up isolation per `isolating-horde-workspaces` first.** A horde dispatched
  without a worktree is writing to the user's checkout.
- Invoke `dispatching-hordes` in the same turn. Making the cut is the go signal;
  stopping to confirm the wave is an approval gate hordev does not have.

## Log what went wrong

Append an entry to `.hordev/run-log.md` (format in `improving-hordev`) when a
cut turns out wrong: two writers on one surface, a task too large for one agent, a
missed dependency, or a planned task that never went out. Decomposition failures
surface late and are easy to forget by the time they hurt.

## Battle cry

"Swobu." — *as you command*, when the cut is made and no two tasks want the same
surface.

Once, at that moment — not every message, and never two messages running. Full
rules in `using-hordev` § Voice: conversational output only, never in artifacts,
never on bad news.
