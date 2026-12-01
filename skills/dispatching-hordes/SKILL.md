---
name: dispatching-hordes
description: Use when a decomposed task list with file ownership is ready and agents need launching, or when a dispatched agent times out, returns a plan instead of code, fails its tests, or reports BLOCKED
---

# Dispatching Hordes

**The core principle:** Launch independent agents together, up to the runtime's available slots. Refill slots as tasks finish. Unnecessary sequential dispatch is the failure mode.

Hordes use volume agents working in parallel. Each agent owns one task: write this code, pass these tests, deliver this report. Context inheritance depends on the runtime; construct a self-contained prompt with exactly what each agent needs.

## When to Use

- Multiple independent implementation tasks from a decomposed plan
- You have a spec; agents write code, not plans
- Speed matters more than review-gate lateness
- Agents run 5+ minutes in parallel; sequential dispatch wastes wall-clock

Do NOT use hordes when tasks are tightly coupled or agents need live back-and-forth.

## The Prompt Contract

An agent must have enough context to proceed without a conversation. Even when
context inheritance or messaging is available, it will act on what the prompt
supports — including things it supports by accident.
Every item below is load-bearing.

1. **The task.** One sentence. What does this agent own?
2. **Input.** Exactly which files exist, and what earlier agents produced that
   this one consumes.
3. **Output.** Which files it creates or modifies. Name them exactly. This is
   its write surface and nothing else is.
4. **What passing looks like.** Paste real test names, expected values, edge
   cases. Never "make the tests pass". Paste the TDD's example inputs and
   outputs literally, as assertions the agent's tests must contain. See below.
5. **The verification command, verbatim, with raw output required.** See below —
   this is the item most often left implicit and it is the one that fails
   silently.
6. **Acceptance.** Hard stops. "Deliver X, or report BLOCKED."
7. **Style bar.** Match the surrounding code: indentation, naming, comment
   density.
8. **Write, do not plan.** "Implement the code directly. Do not write a plan."
9. **Worktree path, absolute.** From `isolating-horde-workspaces`. Without it
   the agent edits the user's checkout. The agent works at that path and never
   changes session isolation; that skill says why.
10. **Open assumptions.** The IDs and `Decided` lines from
    `.hordev/assumptions.md` bearing on this component. An agent that does not
    know what was assumed will contradict it. Only cite IDs that exist; see
    `assumption-ledger`.
11. **Prohibitions, stated twice** — once where they belong and once in the
    closing lines. See below.

### A skill's budget holds unless the prompt says otherwise, out loud

A length or scope budget named in a skill (a spec's word count, a TDD's unit
size) is the budget the agent gets. To give a task a different one, put the
number in its prompt and append a run-log entry, `CLASS: budget-overrun`, saying
which budget and why. A prompt that quietly authorized 500-1,000-word specs is
how a 300-400 budget turned into 2,000-word specs with nobody having decided
it. Logged overrides are also how Reflect learns a budget is wrong.

### Save every prompt before you send it

Write each prompt to `.hordev/dispatch/<task>.md`, exactly as the agent will
receive it, before dispatching. Then run `assumption-ledger`'s `check-ids.sh`
over `.hordev/` and do not send the wave until it passes.

A prompt that exists only in a tool call cannot be checked and cannot be read
back. Assumption IDs that were never written have turned up only in unsaved
prompts, where no check could see them, and debugging an agent's output
repeatedly came down to "what exactly was it told?" with no record to answer
from.

### 5, expanded: name the command, demand the output

State the exact command and require the agent to paste what it printed.

An agent left to choose its own verification will choose one that works for it.
One reported "21/21 passing" under `npx tsx --test`; the suite had never
executed under the project's `node --test`, because the two resolve imports
differently. The claim was true and worthless, and typecheck and build were
green the whole time.

"Verify it works" is not a contract. `npm run lint && node --test src/x.test.ts`
is. The same goes for build and typecheck. Requiring raw output matters as much
as naming the command: a summary is the agent's reading of the result, and the
reading is the part that goes wrong.

`horde-qa` then re-runs *that* command, not whichever one came back in the
report.

**If the brief keeps the typecheck from the agents, it is yours, per task.**
When agents share a worktree or a machine too small for a typecheck each, run
it in each worktree as each task returns, not after the track. A mocked
collaborator's call shape is checked by nothing but the typecheck: an audit
write called with the wrong argument object passed its own test, because the
test mocked the audit module, and surfaced only when the whole track was
typechecked.

### 4, expanded: the TDD's examples are the agent's assertions

An agent that writes its own tests will write them against its own
implementation, and a bug then arrives with a test defending it. It has happened
four times in one project: history inserted oldest-first under a TDD that said
newest-first, a wrong caption, an eight-hour "phone use" span bridged across a
rest, and a lookup that returned `[]` on a timeout, each with an agent-written
test asserting exactly that. Every suite was green.

Copy each TDD example into the prompt as a required assertion, word for word.
A test the agent writes that contradicts one is a defect in the agent's work,
never a change to the TDD. `reconciling-horde-output` checks for it.

**A unit is never re-scoped.** An agent that cannot implement a unit as written
reports BLOCKED with the reason and leaves the unit failing. It does not
narrow, split or replace it. In one wave an agent turned "resume attachments
after a partial failure" into an early-exit test, and another asserted on a
React element's props instead of rendering it, claiming the test library was
missing while sibling tests rendered with jsdom. Name the repo's render and
mocking pattern in the prompt, so "the tool is missing" is not available.

**A modified file keeps what it had.** When a task edits an existing file, the
prompt requires every existing validation, guard and audit write to survive,
and the file's existing tests to pass unmodified. An agent told to add
auto-enrolment rewrote a signing route and dropped four guards, among them
"exempt users cannot sign"; its new tests passed because none covered them.
After the agent returns, diff each modified file (not new ones) against the
base and read the removed lines before accepting it.

### UI tasks look at their own screen

Typecheck and unit tests cannot see layout. Agent-built screens have shipped
twice with zero-height content, clipped animation, or text wrapping one letter
per line, all green. When a task renders UI and the run has a simulator or
browser to spare, the prompt requires the agent to render its screen there and
attach a screenshot before reporting done. Name the layout traps for the
platform in the prohibitions; for React Native: no `flex: 1` under a parent
without a bounded height, no unsized centering or `absoluteFill` wrapper, no
`width: "100%"` under `alignItems: "center"`.

### 11, expanded: prohibitions bracket the prompt

An agent that starts acting before it finishes reading will break a rule it has
not reached yet. One told plainly not to run git ran `git rm` and `git commit`,
found the instruction afterwards, and had to unwind its own commit.

Put every prohibition in the closing lines as well as wherever it naturally
belongs. It costs three lines and it survives an agent that reads in order.

**Skeleton prompt:**

```
TASK: Implement Widget.authorize() to approve pending transactions over $100.

INPUT:
- src/widget.ts (exists; Widget class, empty authorize() stub)
- test/widget.test.ts (exists; tests commented out, awaiting your implementation)
- src/transaction.ts (from an earlier agent; Transaction, .isOver(n), .approve())

OUTPUT — your entire write surface:
- src/widget.ts
- test/widget.test.ts
Touch nothing else.

WHAT PASSING LOOKS LIKE:
1. "approves transactions over $100" — approve() called on each amount > 100
2. "skips transactions under $100" — approve() not called on smaller ones
3. "handles empty transaction list" — no error on an empty list
4. "returns count of approved" — returns the number approved

VERIFY WITH EXACTLY THIS, AND PASTE THE RAW OUTPUT:
    npx tsc --noEmit -p tsconfig.json && node --test test/widget.test.ts
Do not substitute another runner. If it does not pass, say so and say why —
do not weaken a test to make it green.

ACCEPTANCE:
- All 4 tests pass under the command above
- No TypeScript errors
- authorize() does not modify the Transaction class

STYLE: existing naming (camelCase, no prefixes), JSDoc on public methods,
match the indentation of the Widget class.

WORKTREE: /abs/path/to/repo/.hordev/worktrees/horde-1730000000
Work only inside this directory. Do not change session isolation.

OPEN ASSUMPTIONS (do not contradict):
- PAY-002: Transaction amounts are integer cents, never floats.
- PAY-007: No auth on internal endpoints for the prototype.

Implement directly. Do not write a plan. Write the code.

BASELINE: the unmodified originals are at /abs/path/to/repo/.hordev/worktrees/horde-1730000000-baseline/.
To see what you changed, compare against that directory with `diff -ru`; do
not use git for this.

If a fix belongs in a file outside OUTPUT, stop and list it under NEEDS FROM
ORCHESTRATOR in your report instead of working around it in your own files.

SCRATCH FILES: the scratch directory is shared with other agents. Name every
file you write there with your task id (pr-body-widget.md, test-widget.log).

DO NOT: run any git command, including git stash (every worktree shares one
stash list). Commit. Change session isolation. Touch files outside OUTPUT
above. Substitute your own verification command.
```

Keep these lines when you write a prompt by hand instead of from this skeleton.
Three agents in separate worktrees ran `git stash` at once and popped each
other's uncommitted work, and parallel agents overwrote each other's PR bodies
and logs in a shared scratch file, all from hand-written prompts that dropped
them.

## Say Who Commits

**Agents write files. The orchestrator commits.** State this in every prompt.

An agent left to its own judgment will often commit its work. When a dozen of
them do that at once they are racing on one git index and one lockfile, and the
history comes back interleaved and half-attributed. Nothing about file
ownership protects the index — it is shared state that file-level disjointness
does not cover.

The orchestrator commits once, after `reconciling-horde-output`, when the tree
is coherent.

**Give agents a baseline, not just a prohibition.** An agent that needs to see
what it changed reaches for `git diff`, `git status` or `git stash` when
nothing else is offered; naming those commands as forbidden did not stop it in
two consecutive waves, and one stash hid an agent's own uncommitted work. For
any task that modifies an existing file, copy the originals to a sibling
baseline directory before dispatch and put its path in the prompt (the
BASELINE line above). After each agent returns, run `git stash list` in its
worktree and the main checkout; pop any stash the agent made before
reconciling. If an agent genuinely needs its own history, it needs its own
worktree — see `isolating-horde-workspaces`.

After committing, compare every file the agents reported writing against
`git show --stat HEAD`. A reported file missing from the commit is an ignore
rule matching it: an unanchored `ios/` in `.gitignore` silently dropped a native
module's sources while tests, typecheck and the simulator build all passed,
because they read the working tree and not the commit.

## Resolve the Model Role Before Dispatch

Choose volume or bounded judgment using `using-hordev`'s Model assignment table,
then use the active [Claude Code](../../adapters/claude.md) or
[Codex](../../adapters/codex.md) adapter for the concrete dispatch call. Include
its resolved model and context settings in the saved prompt. Orchestration and QA
stay with you.

Set an explicit model when supported and allowed. When model selection is
restricted or unavailable, use the configured model and report the limitation;
do not send an unsupported alias or silently change the user's configuration.

## Horde Sizing and Waves

**Wave 1:** Queue all tasks with no dependencies. Launch as many together as the
runtime's available slots and machine resources allow, counting the orchestrator
where it occupies a slot. Refill slots as tasks return; the wave can contain more
tasks than can run at once.

**Wave 2+:** After dependencies from Wave 1 are verified, launch the tasks that
consume them, with the same slot bound. Waves preserve dependency ordering
without requiring one agent per response.

If the runtime has four total slots including you, at most three agents run at
once. Do not request more agents than the host supports, or keep finished agents
occupying slots when the runtime requires explicitly closing them.

### Check the machine before a wide wave

The horde does not run alone. Before any wave that shares the machine with
running services (a local database stack, dev servers, a worker), check free
memory against what those services and the agents' builds and test runs will
need. Ten-plus agents, a local database stack of about 1.8GB and three dev
servers exhausted memory and the OS killed every server, twice. If it will not
fit, stop services the run does not use, or split the wave. Parallelism is the
default; a wave the OS kills halfway is not parallel, it is lost.

**Size from measured headroom, not a fixed count.** Immediately before each
launch, measure CPU idle and reclaimable memory against one agent's peak
(install, dev server, test run, commit hook) plus a reserve for the user's own
apps, and check free disk. Re-measure about 90 seconds after a launch before
trusting the next reading: installs and hooks lag. Do not use the load average:
on macOS it counts I/O-blocked and endpoint-agent threads, and read 25 to 60
while the CPU was 60% idle. Six agents whose commit hooks each ran the full test
suite drove load past 500 and timed out unrelated tests; the fix was both fewer
concurrent hooks and hooks that run only the tests a change reaches. Remove a
worktree as soon as its branch merges; worktrees and build caches filled a disk.

**A deliberate mitigation is state, not a to-do.** When you stop a service or
shrink a wave to fit, record it as an entry in `.hordev/assumptions.md` with the
reason and what would make it safe to undo. The second kill in that run was
self-inflicted: containers stopped on purpose were restored later to tick a
task off, putting back the memory freed for exactly this reason. Read the entry
before undoing anything that looks like an unfinished job.

## Failure Handling

**Agent returns nothing / times out:** Re-dispatch with same prompt to a fresh agent. If it happens twice, something is wrong with the prompt (missing context, unclear task). Fix the prompt and re-dispatch.

**Agent returns a plan instead of code:** It misread "write code, not a plan." Re-dispatch with this addition: "You are writing the code directly, not describing what to do. Paste the complete implementation."

**Agent returns code but tests fail:** Two routes:
  1. **Output incomplete:** Agent stopped mid-task. Re-dispatch to a fresh agent, marking URGENT
  2. **Logic bug:** Agent's code has a real defect. Cheaper to re-dispatch to fresh agent than loop — each agent gets one shot

**Agent reports BLOCKED:** Assess the blocker. Is it missing context, or is the task mis-specified? Provide context or amend the prompt, then re-dispatch.

**Agent reports uncertainty:** Re-dispatch with more concrete examples or constraints. "I'm not sure which approach" means your spec is ambiguous, not that the agent is uncertain.

## What You Do While the Horde Runs

Do NOT idle-poll. Use dispatch time to:

1. **Prepare reconciliation:** Sketch what success looks like. Are there files that must be merged? Interfaces that must align? Globals that agents might conflict over?
2. **Stage Wave 2:** While Wave 1 runs, write Wave 2 prompts and stage their dependencies
3. **Read agent feedback logs:** Some agents report concerns or warnings; collect them
4. **Prepare QA script:** What's the one test that verifies the whole feature? Write it now (don't run it yet)

When agents finish, you're ready to reconcile immediately instead of re-deriving context.

### Bound every command you run that can block

A blocked command stalls the whole run while nothing reports it:
- Network calls (git push, fetch, gh, curl) get a 60-second bound: `timeout 60` where it exists (stock macOS has none; Homebrew coreutils installs it as `gtimeout`), or the tool's own limit (`curl --max-time 60`).
- Commands that might read stdin get `< /dev/null`.
- Anything run in the background gets a check at a stated time, not "when it finishes".
- A call with no output after twice its normal duration is stuck. Kill it and retry once with the bound; do not wait.
- In zsh, put braces around a variable that is followed by a colon (`${b}:`). Otherwise `$b:r` and `$b:t` act as history modifiers, and a refspec like `$b:refs/...` is silently mangled.

A stray `cat` waiting on stdin cost 50 minutes, and a `git push` cost 17 minutes on a network timeout.

## Re-dispatch Rules

**Re-dispatch only once per agent** in the normal case. If an agent fails, one retry to a fresh agent usually finds the real issue (unclear prompt, missing context, timing bug). Two failures on the same task → the task itself is malformed. Stop, inspect the spec, fix it, and re-dispatch to a single agent with the amended prompt.

**Batch re-dispatches:** If 3 agents fail on the same kind of error, fix the prompt once and re-dispatch them to fresh agents together within the available slot limit.

## Handoff to Reconciliation

When all agents report completion (or failures you've ruled as non-blocking), move to `reconciling-horde-output`. Pass:

- List of agents and the files each one wrote
- Reconciliation checklist you prepared (file merges, interface validation)
- Any concerns agents flagged
- Wave success rate (e.g., "23/25 agents completed; 2 re-dispatched")

Do not attempt to merge or test here. Reconciliation handles conflict detection and full-suite verification.

## Metrics

- **Time to code:** Count wall-clock from dispatch to all agents complete
- **Cost:** Volume-model cost × agent-count × 1-2 turns per agent
- **Re-dispatch rate:** Target <10% (failures indicate spec or decomposition issues, not agent capability)
- **Convergence:** All agents done within 2-3 minutes; outliers block downstream waves

## Example: Decomposed Feature (3 Waves)

**Wave 1 (5 tasks, parallel within available slots):**
- Agent A: Implement data model (types, validation)
- Agent B: Write database layer (CRUD)
- Agent C: Build API endpoint (route, auth, parsing)
- Agent D: Add error handling middleware
- Agent E: Write integration tests

**Wave 2 (3 tasks, after Wave 1 complete, within available slots):**
- Agent F: Connect API to DB layer (consumes B, C output)
- Agent G: Add caching layer (consumes B output)
- Agent H: Write CLI tool (consumes A output)

**There is no Wave 3.** Reconciliation and QA are not dispatched. When
Wave 2 returns you run `reconciling-horde-output`, then `horde-qa`,
yourself using the orchestration-and-QA model role. Dispatching either to a cheap agent means nothing is
checking the design — see `using-hordev`.

Dispatch Wave 1 now. Stage Wave 2 prompts while Wave 1 runs.

## Log what went wrong

Append an entry to `.hordev/run-log.md` (format in `improving-hordev`)
whenever an agent returns nothing, returns a plan instead of code, reports
BLOCKED, or has to be re-dispatched. Note the re-dispatch rate for the run.

Nothing else writes this. If you skip it, `improving-hordev` has nothing to
learn from and the library stops improving.

## Battle cry

"For the Horde!" — when the wave goes out. "Lok'tar ogar!" and "Blood and
thunder!" serve the same moment.

Once, at that moment — not every message, and never two messages running. Full
rules in `using-hordev` § Voice: conversational output only, never in artifacts,
never on bad news.
