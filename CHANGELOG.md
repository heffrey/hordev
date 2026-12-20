# Changelog

Most releases since 0.4.0 are amendments `improving-hordev` proposed from a run
log. A failure seen twice earns a rule; seen three times, a rewrite.

Versions 0.2.0 through 0.4.0 were tagged retroactively. There is no release
before 0.2.0.

## 1.0.0 — 2026-12-20

The first stable release. It folds in 0.8.6 and 0.9.0, which were never
released, so an install on 0.8.5 gets all of it at once. 1.0.0 was built by a
hordev run on this repository.

### What you will notice, and what to do

- **Two hooks now block subagents.** Both act only while a wave is open. Before
  dispatching, run `skills/dispatching-hordes/check-dispatch.sh open <worktree>
  <prompt>...` (the wave gate); after reconcile, run `check-dispatch.sh close
  <worktree>`. With no open wave, the main session and every other session are
  untouched, and the saved prompts of a finished run do not turn the hooks on.
  `dispatching-hordes` tells the orchestrator to do this, so you do nothing
  unless you dispatch by hand.
  - The gate refuses a prompt whose `OUTPUT` block it cannot read one way, a path
    that no file can match (`src/a.ts:12`, `src/widgets/...`), two prompts that own
    the same file, and an assumption ID the ledger does not define. When it passes,
    it prints what each prompt may write, and each path that a later bullet of the
    prompt starts with.
  - The guard (`subagent-guard.sh`, `PreToolUse`) denies a subagent git that
    writes, `EnterWorktree`, and a write to a file no prompt in the wave lists
    under `OUTPUT`. `git stash list`, `git tag -l` and other read-only forms go
    through, and so do dry runs and a `git fetch` that writes no local branch. It
    looks inside `bash -c`, `$(...)` (in a heredoc too), `xargs`, `sudo` and
    `find -exec`; `tests/fixtures/guard-denied.tsv` lists the commands it is tested
    to refuse.
    It is a guardrail, not a sandbox; the README lists what it misses.
  - The stop gate (`subagent-stop.sh`, `SubagentStop`) sends a worker back once
    if it stopped before doing any work, or left a stub marker in a file it
    reports on. It reads the transcript: a worker that called no editing tool and
    ran nothing but commands that read goes back whatever it says, unless it states
    that it is BLOCKED, what it needs, or that nothing needed changing. After any
    other command the last message decides. An agent whose prompt lists no file is
    not judged, nor is one told to check what another agent was asked to do. Being
    sent back costs the worker one turn.
    On 287 plans and questions from workers that had only read, it sent back 279.
    When the worker had also run the tests it sent back 14 of 93, so `horde-qa` has
    to catch the rest. Of finished reports it sent back none of 176 whose agent had
    edited a file, 4 of 72 that had worked through Bash, and 9 of 72 that had run
    the tests and found nothing to change.
  - `HORDEV_GUARD=off` turns both off. It is the only value.
- **Session start.** `session-start.sh` takes 0.02 s on macOS with Bash
  3.2, down from 5.6 s, by escaping the skill line by line (from PR #11).
- **The whole entrypoint skill arrives.** Claude Code cuts a hook's text at
  10,000 characters and shows the model the first 2,000. In 0.8.5 `using-hordev`
  was 13,738, so a session saw its opening and a file path. It is now under the
  cap, and the suite fails if it grows past it.
- **The Stop hook is cheap.** `reflect.sh` no longer recounts failures across
  every indexed run log on every turn. It keeps a checksum of what the count
  depends on in `~/.claude/hordev/counted` and recounts only when that changes.
  On macOS with Bash 3.2 and 25 logs on disk, a turn in a project that has never
  used hordev went from 0.86 s to 0.05 s. `counted` is a cache; delete it at any
  time and the next turn recounts.
- **Reflect finds every worktree.** `reflect.sh` now reads run logs in every
  worktree `git worktree list` reports, wherever it lives, and counts all
  worktrees of one repository as one project. It was limited to
  `.claude/worktrees/*/`. It waits while a wave is open, and does not ask again
  once the session has sent out its Reflect agent. A run that did as the skill
  says was asked anyway, and its answer took the place of its final message. On
  macOS it also took projects whose folder names differ only in Japanese or Chinese
  characters for one, and no longer does.
- **`check-ids.sh` no longer passes a file it half read.** On macOS, awk gave up
  at the first line where a three-byte slice split a character such as an
  arrow, and every ID below it went unchecked. It now reads the whole file and
  exits 2 when it cannot read one, which keeps the wave gate shut. It no longer
  calls a defined ID missing, which it did now and then on a busy machine. It also
  skips both ends of an ID range such as `NS-100..NS-199` and ignores `CWE-`
  ids (0.8.6). `HORDEV_ID_IGNORE` still adds prefixes.
- **`validate-run-log.sh` explains an old log.** A log with no `EVENT:` line gets
  one diagnosis and the field mapping from the pre-0.8 prose format, not an
  error per line.
- **README has a "What 1.0 promises" section.** It lists what will not change
  inside 1.x: artifact paths, the run log's five fields and classes, the
  `OUTPUT` grammar and `WORKTREE:` line, six `HORDEV_*` variables, four files in
  `~/.claude/hordev/`, skill names, and four scripts' names, arguments and exit
  codes. Breaking one needs a major version. Skill wording, overlays, hook
  internals and evals are not promised.
- **Evals and tests.** `evals/scenarios/<skill>.md` replaces `evals/scenarios.md`:
  86 scenarios, one file per skill, each able to require several patterns,
  forbid others and load an overlay. `evals/run-evals.sh` takes
  `[--dry-run] [--skills <dir>] [--jobs <n>] [filter]`. `tests/skill-anchors.txt`
  lists one phrase per rule, so a compression that drops a rule fails the
  suite, and `SKILL.md` is capped at 1,600 words as well as 200 lines.
  `tests/run.sh` runs every test file at once (about a minute).
  `evals/live-hooks.sh` runs the hooks against three real headless sessions, one
  in auto mode; run it before releasing a change to `hooks/`. CI does not.

### Skill changes

New rules, by the skill that owns each:

- `rapid-spec`: a checkable fact cites its primary source; a safety property is
  checked against the code that enforces it; a seam in scope names both sides;
  a mid-run correction gets the same review as the spec; the word budget leaves
  out the quoted request; a build that changes something the request never
  mentions is a misread.
- `writing-tdds`: every Protocol has a production implementation or a stated
  deferral; a fake fails the way the real client fails; a dedupe test counts
  the work; a safety property meets a misbehaving dependency. From 0.8.6:
  dry-run each unit against the Implementation Notes, assert the shape each call
  site sends to an external API, prove an absence scan read files, and keep
  timeout margins wide. Date logic loads the ship overlay in `explore` mode.
- `decomposing-for-hordes`: no unowned obligation; values from one shared pool
  are assigned, not picked; the forced-edit grep is keyed on the files a task
  owns. New overlay `wave-zero-checks.md`.
- `dispatching-hordes`: the wave gate, `check-dispatch.sh open` and `close`; an
  agent that needs a file it does not own stops and says so; the linter joins
  the verify command; every name put in a prompt is grepped first; safety
  prompts invite pushback; every wave ends in a checkpoint commit. New overlays
  `wave-gate.md`, `machine-limits.md` and `ui-mobile.md`.
- `isolating-horde-workspaces`: the setup block uses the worktree the session is
  already in instead of adding a second one whose writes are refused; the base
  is the branch the user named, only the files the work needs are carried in,
  and the user's work is never stashed or discarded (the last two from PR #11).
  Each run gets its own branch, tracking nothing, even when the base exists only
  on the remote, and the block prints the base it used. The horde's worktree is
  ignored in the user's checkout, where `git add .` used to commit it as a
  submodule. A per-agent worktree now sits in `.worktrees/` inside the horde's,
  ignored by git: a pinned session can write there, and a checkpoint does not
  commit it. Teardown removes those first and
  stops at one that holds uncommitted work. The checkpoint before it stops when the
  worktree is gone; in 0.8.5 `git add .` and `git commit` then ran in whatever folder
  the session was in, which could be the user's checkout.
  `tests/isolation-setup.test.sh` runs all four blocks as printed.
  Sibling repositories move to the overlay `sibling-repos.md`.
- `reconciling-horde-output`: when new code fails an old test, an independent
  source says which is wrong; lint runs at every wave; a shim written to
  respect file ownership is removed; the wave is closed before QA.
- `racing-prototypes`: bound every candidate by something you can observe
  (wall-clock, turns or deliverables), not a token count (from PR #11).
- `horde-qa`: check where the code runs and mirror CI and the full build; diff
  against the default branch as fetched now; trace every instruction, module,
  Protocol, computed field and interface the spec names back to source. The
  instructions that 0.9.0's compression had dropped are back. QA ends: one fresh
  pass over the fixes, and after that only a blocker is fixed before handover. New
  overlays
  `mobile-native.md`, `pr-merge-gate.md` and `web-deploy.md`.
- `debugging-in-a-horde`: an automated browser is not a boundary. Two statistics
  (70% of bugs at seams, seam bugs 7 to 1) are gone: no run log supports them.
- `using-hordev`: a run is not done until horde-qa has written its report; shared
  concepts get one name and one owning slice before parallel slices go out; a
  spec the user already trusts is named as a superpowers job; a prompt gives the
  end state that parallel tasks reach, not a count a sibling is changing.
- `writing-hordev-skills`: an eval scenario asks for a closed answer where it can,
  and a changed pattern is tried on wrong answers too.
- `horde-status`: `horde-qa: NOT RUN` leads the report when a run reconciled with
  no QA report.
- `assumption-ledger`: an entry that hands work to QA is listed in the QA plan
  by ID.
- `improving-hordev`: the `unchecked-fact` class (a checkable fact asserted from
  memory, and the tests agreed with it: five entries in two projects) and
  validate the run log after every append. From 0.8.6, the `tdd-defect` class: a
  TDD unit that could not be passed correctly as written.

From 0.9.0:

- Stage 5 (Verify) dispatches a fresh `opus` agent given only the verbatim
  request, spec, TDD, ledger, worktree and `.hordev/dispatch/`.
- Specs declare `Mode: explore` or `Mode: ship`. `explore` runs thin happy-path
  TDDs; `ship` adds boundary and route TDDs, deployed-runtime smoke and merge
  gating.
- `writing-tdds` runs on `sonnet`, not `haiku`. `dispatching-hordes` retries a
  worker logic bug once on a fresh `sonnet` agent before calling a task
  malformed.
- Stack playbooks moved out of the core skills into `overlays/`, so every
  `SKILL.md` stays under 200 lines. `improving-hordev` routes a proposal to
  `SKILL.md`, an overlay, or `hooks/`.

### Credit and scope

Four parts came from PR #11 by @DTrejo: the session-start escaping, finding run
logs through `git worktree list`, the base-branch and user's-checkout rules in
`isolating-horde-workspaces`, and the observable bounds in `racing-prototypes`.
The Codex launcher and runtime adapters in that PR are not in 1.0.0. Codex
support is deferred to a later release; hordev ships no per-harness adapters.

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
