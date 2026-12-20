# Changelog

Most releases since 0.4.0 are amendments `improving-hordev` proposed from a run
log. A failure seen twice earns a rule; seen three times, a rewrite.

Versions 0.2.0 through 0.4.0 were tagged retroactively. There is no release
before 0.2.0.

## 0.9.0 — 2026-12-19

Architectural upgrades moving repeated mechanical prohibitions from prose into
hooks, decoupling verification from orchestrator context, separating run modes,
and splitting stack-specific playbooks out of core skills:

- **Deterministic execution hooks (`hooks/`):**
  - `hooks/subagent-guard.sh` (`PreToolUse`) hard-blocks subagents from
    mutating `git` commands, calling `EnterWorktree`, escaping a worktree into
    the main checkout, or editing files outside declared `.hordev/dispatch/`
    `OUTPUT` write surfaces (`HORDEV_GUARD=off` disables; orchestrator calls
    are untouched).
  - `hooks/subagent-stop.sh` (`SubagentStop`) blocks plan-instead-of-code
    replies and unfinished stub markers in files the worker reports touching
    (concurrency-safe in shared worktrees; respects `stop_hook_active`,
    `BLOCKED`, QA, and Reflect).
- **Fresh-context independent QA (`using-hordev`, `horde-qa`):** Stage 5
  (`Verify`) now dispatches a fresh `opus` subagent given only the verbatim
  request, spec, TDD, ledger, worktree, and `.hordev/dispatch/` — eliminating
  orchestrator confirmation bias and end-of-run context saturation.
- **Explicit run modes (`explore` vs `ship`):** Specs declare `Mode: explore`
  (thin happy-path prototyping with `prototype-first` deferrals) or `Mode: ship`
  (full boundary/route TDDs, deployed-runtime smoke, and merge gating),
  resolving the tension between exploratory prototyping and production delivery.
- **Model tiering & cascade retry escalation:**
  - `writing-tdds` moves from `haiku` to `sonnet` (single-agent contract that
    every worker compiles against with no approval gate).
  - `dispatching-hordes` escalates worker logic-bug retries to a fresh `sonnet`
    agent with the failing raw output and diff before declaring a task
    malformed.
- **Core skills under 200 lines + stack `overlays/`:** Extracted stack/platform
  playbooks into conditional `overlays/` files under `decomposing-for-hordes`,
  `dispatching-hordes`, `writing-tdds`, and `horde-qa`, bringing all 16
  `SKILL.md` files under 200 lines (3,319 → 2,174 total lines).
  `improving-hordev` now routes Reflect proposals across three targets:
  universal `SKILL.md`, `overlays/<stack>.md`, or `hooks/`. Fixed minor prose
  drift in `racing-prototypes` (battle cry) and `reconciling-horde-output`
  (stateless fresh-agent re-dispatch).
- **Skill hygiene CI & behavioral evals:** Added `tests/skills-eval.test.sh`
  (enforcing `<= 200` lines, frontmatter triggers, overlay link integrity,
  hook syntax, and cross-skill contracts) and `evals/scenarios.md` +
  `evals/run-evals.sh` for fresh-model behavioral checks.
## 0.8.6 — 2026-12-06

A new failure class, `tdd-defect`: six entries in one project's two runs,
filed as `other`, where the TDD unit itself could not be passed correctly as
written. Three were caught because the implementer reported BLOCKED instead of
bending the test, which is the existing rule working; the new rules move the
catch to the TDD.

- `improving-hordev`: the `tdd-defect` class.
- `writing-tdds`: dry-run each unit against the Implementation Notes (every
  Given reachable, every retry names its call and has a unit); assert a value
  handed to an external API in the shape each call site sends today; a scan
  for absent content proves every scanned location contributed a file and is
  run once with a planted violation; a unit racing a timeout keeps winners ten
  times inside it and never goes under 100 ms.

From a failure seen in two projects:

- `assumption-ledger`: `check-ids.sh` skips both ends of an ID range
  (`NS-100..NS-199`) and ignores `CWE-` ids. Ignoring every undeclared prefix
  was proposed and declined, since a run's first phantom has an unseen prefix.

## 0.8.5 — 2026-11-30

`green-but-broken` recurred: six entries in one project's run, from
three root causes. Each cause gets a rule rather than one rewrite, because
the existing QA step already caught every one of them; the rules move the
catch earlier, to the stage that introduced the defect.

- `dispatching-hordes`: a TDD unit is never re-scoped (the agent reports
  BLOCKED instead), a modified file keeps every existing guard and its
  existing tests, and the orchestrator reads the removed lines of each
  modified file. When the brief keeps the typecheck from agents, the
  orchestrator runs it per task as each returns.
- `writing-tdds`: every route TDD has one unit against the real handler and
  a scratch database, a not-found unit per lookup by id, and a
  wrong-content-type unit per body parser.
- `decomposing-for-hordes`: new section "Wave 0 is done when it has run" —
  apply new migrations to a scratch database, run the production build with
  contract files in place, and never pipe a generator through npx into a
  file, before dispatching the wave that depends on them. The section also
  renders every shared component once and measures before prescribing an
  allowlist or baseline format.

Other amendments from the same runs, each from a failure seen more than once:

- `dispatching-hordes`: agents get a baseline directory to diff against
  instead of git; `git stash` is forbidden by name, and the orchestrator
  checks the stash list after each agent. Scratch files carry the task id.
  Size each wave from measured CPU and memory headroom, not the load
  average. Bound every command that can block (network timeouts,
  `< /dev/null`, zsh `${b}:` refspecs).
- `decomposing-for-hordes`: files outside every task's OUTPUT that a task's
  change forces edits in (registries, tests naming a renamed string, anything
  mentioning a gated feature) are shared surfaces; grep for them before
  cutting.
- `writing-tdds`: every success criterion and every surface a value appears
  on gets its own unit.
- `horde-qa`: drive every new interaction and screenshot the state it
  produces; verify print output by rendering it, NOT DONE when it cannot
  run; check UI on seeded data and in a timezone west of UTC; check copied
  literals against their reference. When merging is approved, gate each
  merge on a fresh check and wait for main's CI between merges.
- `rapid-spec`: before handoff, check the delta against the default branch
  and whether the build as read would deliver the request.
- `reconciling-horde-output`: PRs green alone can be red together; land
  ratchet changes last and run the slowest suite on main after a batch.
- `isolating-horde-workspaces`: setup is done when the worktree can run and
  typecheck (env file, unsilenced codegen, git hooks).

New skill: `horde-total-progress` — merged versus remaining PRs for a whole
workstream, a velocity projection in business days, and a gantt chart.

Contributed by @DTrejo (#10).

## 0.8.4 — 2026-10-08

`green-but-broken` cleared the recurring bar: four entries across two logs
where every check passed and the real runtime did not work — an unmigrated
dev database, a mutation route that leaked drafts on an empty body, a server
page that fetched its own API on an unset URL and rendered empty in the
deployed pod, and a hook verified only by syntax.

- `horde-qa`: new checklist step 3a, "Deployed-runtime smoke, for every new
  surface" — run the production build configured as deployed, load every new
  page and check it holds real data, probe every new or changed mutation route
  as the least-privileged role with `{}` and unknown-field bodies, apply the
  branch's migrations to the database the runtime reads, and name anything that
  could not be run as unverified. Scoped as one step rather than the full
  rewrite the bar schedules, because step 3 already required the real path; the
  escapes were the specifics it left implicit.

## 0.8.3 — 2026-10-06

Amendments from the first Reflect run on this clone. `format-drift` cleared the
recurring bar: three agent-written artifacts invented their own format because
no prompt showed them the canonical one.

- `decomposing-for-hordes`: new "Artifact paths and formats" bullet in What
  Stays With You — shared artifacts (spec files, TDD files, run log, assumption
  entries) are interfaces; their canonical path and exact format must be inlined
  in every agent prompt that reads or writes one.
- `writing-hordev-skills`: trigger test added to the Description field section —
  a description naming the skill's own actions instead of the user's situation
  fails as a trigger condition.

## 0.8.2 — 2026-09-25

Reflect wrote proposed amendments to each project's
`.hordev/proposed-amendments.md`. hordev is amended from its clone, so they
piled up where nobody applied them: 13 files, mostly worktree copies, held 8
proposals, 3 already applied and 5 never read.

- Proposals go to one file, `~/.claude/hordev/proposed-amendments.md`
  (`$HORDEV_HOME` when set), beside `runs.md`, under a heading naming the
  project. A rule already proposed from another project gets this project's
  entries added to its section instead of a new one.
- The rule is stated in `improving-hordev`'s guardrails and in `CLAUDE.md`.
  `using-hordev`'s Reflect stage and `hooks/reflect.sh` quote the new wording.
- New `tests/amendments-location.test.sh` fails if any skill, hook or script
  points proposals at a project's `.hordev/`.

## 0.8.1 — 2026-09-24

The reflect hook decided a log had grown from its modification time, so it asked
for reflection twice in one session on entries already reflected on: once for
worktree copies of a log, once after a fast-forward rewrote the main checkout's
copy. The same copies inflated the cross-run tally, counting one failure once
per worktree.

- `reflect.sh` asks only about entries it has not asked about before, keyed on
  each entry's EVENT text and remembered in `~/.claude/hordev/reflected`.
  Checkouts, merges, worktree copies and back-filled CLASS fields stay silent. A
  log with no parseable entry is keyed on its whole content. Without a writable
  home it falls back to the old stamps, and on upgrade it seeds the list from
  logs those stamps already mark as reflected.
- `tally-classes.sh` counts each entry once, in the first log that has it, and
  convergence counts only logs that add an entry, so a copy is not a run.
- New `entry-keys.sh` is the one parser of an entry's identity; both scripts use
  it.

## 0.8.0 — 2026-09-24

Amendments from the run logs written since 0.7.0, across three projects and
about ten runs. Each rule below was seen at least twice.

- `dispatching-hordes`: the TDD's examples go into the prompt verbatim as
  required assertions. Agent-written tests had defended the agent's own bug four
  times. UI tasks render their own screen and attach a screenshot, with the
  platform's layout traps named in the prohibitions. After the commit, agents'
  reported files are checked against `git show --stat HEAD`.
- `reconciling-horde-output`: "build" means the build that ships (production
  build, bundler, release configuration), not typecheck and tests. A new step
  checks every TDD example is asserted as written. Gates read exit codes, not
  grepped output.
- `isolating-horde-workspaces`: dispatched agents never call `EnterWorktree`.
  A session has one isolation pin, and three race agents moved it out from under
  each other.
- `horde-qa`: every external call is observed live, once succeeding and once
  failing, and a failure must not look like an empty result. A device build is
  verified running, not installed. Three rows added to the lies table.
- `writing-tdds`: inputs shaped like the real source, with the input model
  stated first; a failure test for every external call; calendar days through
  one local-date helper. Units that need only contracts are dispatched on a
  contracts file and never wait for the TDD.
- `rapid-spec`: platform gates (entitlements, signing, keys, toolchain) are
  probed while the spec is written, and slow native builds start before
  dispatch.

Run logs that cannot be counted:

- Every log written since 0.7.0 fails `validate-run-log.sh`. Entries lack
  CLASS or separators, and one log invented its own WHAT/CAUSE/FIX format.
  Cross-run tallying reads CLASS, so none of those failures could count toward
  a repeat. The skills that write the log point at `improving-hordev` for its
  format, and agents rarely load it.
- `reflect.sh` now runs the validator on each grown log and asks for malformed
  entries to be rewritten while the session that wrote them still has context.
- `validate-run-log.sh` flags invented fields before the first separator. A log
  written entirely in another format used to pass as "ok, 0 entries".

## 0.7.0 — 2026-09-13

Fifteen changes from two runs' evidence, read together, plus reflection that
switches itself off. Adds `tests/run.sh`, a dependency-free bash suite that runs
every hook and script against fixture projects.

Mechanisms that silently did not work:

- The reflect hook looked only in the main checkout, so it never fired for a
  run isolated in a worktree. It now scans `.claude/worktrees/*/.hordev/` and
  stamps each log beside itself.
- The hook and the Reflect stage gave contradictory instructions. `using-hordev`
  now owns the procedure; the hook quotes it, and a test fails if they drift.
- Run-log entries gain `CLASS`, from a fixed vocabulary. The hook indexes every
  log in `~/.claude/hordev/runs.md`, and `tally-classes.sh` counts classes
  across runs, so a failure seen once in each of two projects is a repeat.

Rules that depended on discipline:

- `validate-run-log.sh` rejects prose, headings and malformed entries; Reflect
  runs it before tallying.
- Dispatch prompts are saved to `.hordev/dispatch/<task>.md`, and
  `check-ids.sh` fails a wave that cites an assumption ID the ledger lacks.
  `assumption-ledger` owns the rule.
- `rapid-spec` scales its word budget to the feature (400 / 800 / split);
  overriding a budget means stating it in the prompt and logging it.

Gaps:

- `horde-qa`: the real path observed in the real runtime is a required step,
  with a named negative control per critical claim; says what verification
  becomes without a TDD; five more lies in the table.
- `dispatching-hordes`: check memory before wide waves; a deliberate
  mitigation is a ledger entry, not a to-do.
- `horde-status`: a service a report names is checked at the moment of
  reporting.
- `isolating-horde-workspaces`: a pattern for sibling repositories.
- Model assignment has a `sonnet` tier for bounded judgment on existing code.
- `assumption-ledger`: new infrastructure is Existential by default;
  `rapid-spec` states the operating context and sizes the design to it.
- `improving-hordev`: releases go through `scripts/version.sh`, and a committed
  amendment does not reach the running session until the plugin updates.

Reflection goes dormant once converged: the 10 most recent indexed runs, from at
least 3 projects, repeat no failure class. The hook says so once and goes quiet,
and wakes if a class recurs. `HORDEV_REFLECT=on|off` overrides.

## 0.6.1 — 2026-09-13

Four amendments, each seen at least twice in one project's run log.

- `assumption-ledger`, `rapid-spec`: ledger IDs carry a per-run prefix
  (`PK-001`, not `A-001`). Names that must be unique across the repository are
  chosen against the default branch as fetched now. Two concurrent runs had
  allocated the same migration number and ledger IDs.
- `writing-tdds`: at least one test carries a value across a whole encoding
  boundary, and examples include an input that separates the plausible wrong
  behavior from the right one.
- `horde-qa`: price a synthetic client before calling a path unrunnable; grep
  for the whole defect class before fixing one instance; confirm every branch a
  mitigation can take, including the one that fires on a legitimate user; read
  tests whose comments justify a surprising result.

## 0.6.0 — 2026-09-11

Rewrites the two skills that hit the recurring bar in one run.

- `decomposing-for-hordes`: independence is tested over five kinds of write
  surface — files written, files created and everything that then matches them,
  config and environment, live external state, and the orchestrator itself. The
  cut is a checklist dispatched whole; every task is dispatched or deferred with
  a reason.
- `dispatching-hordes`: verification with raw output and bracketed prohibitions
  are numbered items in the prompt contract and appear in the skeleton prompt.
- `scripts/version.sh` bumps or checks the version in all four files that carry
  it, and `scripts/git-hooks/pre-commit` refuses a commit where they disagree.
  0.4.0 and 0.5.0 were bumped in `plugin.json` alone, so installs stayed on
  0.3.0 until this release.

## 0.5.0 — 2026-09-11

- Reflect becomes a sixth stage. After Verify passes, `improving-hordev` is
  dispatched on sonnet and writes only `.hordev/proposed-amendments.md`. Only the
  orchestrator edits skills.
- `horde-status` and the README updated for six stages.

## 0.4.0 — 2026-09-11

Four amendments from a run that failed in five new ways.

- `decomposing-for-hordes`: ownership covers files that do not exist yet, the
  orchestrator is a writer, and a near-miss is a collision.
- `dispatching-hordes`: name the exact verification command, require raw output,
  and repeat every prohibition at the end of the prompt.
- `rapid-spec`: ground specs in source on the branch being built, not in docs;
  never cite an assumption you have not written.
- `horde-qa`: step 0 confirms the suite executed, as the right user. Adds
  invariant tests for data-heavy deliverables.

## 0.3.0 — 2026-09-10

- Adds `horde-status`, a run report shaped for hordev's stages. No task reports
  above 75% before `horde-qa` passes; the assumption ledger is a required
  section, ranked by blast radius; the task table names each agent's model; the
  header states whether the run is isolated in a worktree.

## 0.2.1 — 2026-09-10

- Closes the disguised approval gate. The no-sign-off rule named specs and TDDs,
  so it was evaded by rephrasing ("say the word and I'll dispatch").
  `using-hordev` names that form, and `rapid-spec`, `writing-tdds` and
  `decomposing-for-hordes` hand off by invoking the next skill in the same turn.

## 0.2.0 — 2026-09-06

First release.

- 14 skills: `using-hordev`, `rapid-spec`, `writing-tdds`, `assumption-ledger`,
  `prototype-first`, `decomposing-for-hordes`, `dispatching-hordes`,
  `isolating-horde-workspaces`, `racing-prototypes`, `reconciling-horde-output`,
  `horde-qa`, `debugging-in-a-horde`, `improving-hordev`, `writing-hordev-skills`.
- Plugin manifest and marketplace entry; a session-start hook that injects
  `using-hordev`, and a Stop hook that prompts reflection when the run log grows.
- Worktrees are load-bearing: one per track of work, not per agent. Agents write
  files; the orchestrator commits.
- Each skill ends with a battle cry, with restraint rules in `using-hordev`.
