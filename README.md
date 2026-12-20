# hordev

![A horde of orcs and goblins swarming over a half-built structure, hauling beams
up scaffolding and hammering joists, while one larger orc foreman stands apart in
the foreground reading a plan](assets/hordev-horde.webp)

A skills library for [Claude Code](https://claude.com/claude-code) that trades
interviewing for building.

hordev takes a small amount of input, decides the rest, writes a spec and a
test-driven design without asking anyone to approve them, and then throws a
horde of cheap fast agents at the problem in parallel. The goal is a running
prototype you can judge, quickly, across several directions at once.

It is a descendant of [superpowers](https://github.com/obra/superpowers) and
keeps its tenets: skills as version-controlled markdown, tests before
implementation, artifacts that outlive the session. It diverges on pacing.

## Which one should you use

They are aimed at different jobs, and hordev is not a strict upgrade.

**Use superpowers** when structure is what you need: spec-driven development,
a framework to work inside, long autonomous runs on well-understood work, and
review checkpoints you actually want. That structure is where superpowers earns
its keep, and hordev deliberately gives some of it up.

**Use hordev** when you need to find out fast, and broadly: you are not sure
what to build yet, several approaches look plausible, and the cheapest way to
learn is to have working versions of them in front of you. Breadth is the point
as much as speed — a horde is good at exploring four directions at once, not
just at doing one direction faster.

If you are executing a spec you already trust, hordev's speed buys you little
and costs you the checkpoints. Use superpowers.

## How it works

Every hordev run moves through six stages:

![Six cards left to right, one per stage. Extract (rapid-spec) is amber for
haiku. Design (writing-tdds) and Reflect (improving-hordev) are teal for sonnet.
Cut (decomposing-for-hordes) and Verify (horde-qa) are indigo for opus. Swarm
(dispatching-hordes) is split amber to indigo. Between Cut and Swarm one arrow
fans out into sixteen parallel agents and converges again. Caption: haiku does
the volume. sonnet designs and reflects. opus does the judgment.](assets/six-stage-run.svg)

| Stage | Skill | Model |
|---|---|---|
| Extract | `rapid-spec` | haiku |
| Design | `writing-tdds` | sonnet |
| Cut | `decomposing-for-hordes` | opus |
| Swarm | `dispatching-hordes`, `reconciling-horde-output` | haiku fan-out (sonnet on escalated retries), opus merge |
| Verify | `horde-qa` | opus (fresh context) |
| Reflect | `improving-hordev` | sonnet |

When the right approach is genuinely unknown, the horde goes wide instead of
deep: `racing-prototypes` builds two to four competing versions at once, under
identical budgets and pre-committed judging criteria, and picks a winner on
evidence from running code.

![One spec and TDD splitting into three identical candidate lanes, each in its
own worktree, meeting a line labelled "judged on running code" - one continues as
the winner, the other two continue as dashed lines labelled "kept". Caption:
losing branches stay until you have seen them](assets/racing-prototypes.webp)

Supporting skills: `prototype-first`, `racing-prototypes`, `assumption-ledger`,
`horde-status`, `horde-total-progress`, `debugging-in-a-horde`, `isolating-horde-workspaces`,
`improving-hordev`, `writing-hordev-skills`. `using-hordev` is the entrypoint, injected at session
start by a hook. Stack-specific playbooks live in `skills/<name>/overlays/` and
load conditionally so core skills stay under 200 lines.

### The four decisions that define it

**No approval gate.** hordev never asks you to sign off on a spec or a TDD. It
decides, writes them, and starts building. This is the whole speed bet, and it
is why QA is the most important skill in the library — with nobody approving
the design, verification runs in a **fresh `opus` context** with no sunk-cost
attachment to the orchestrator's choices.

**Every question you did not get asked is written down.** Not asking is only
honest if the decision is visible, so each one becomes an entry in
`.hordev/assumptions.md` with its blast radius and how it will be falsified.
You see the open ones at the end of a run. That ledger is the contract that
makes skipping the interview defensible instead of reckless.

**Cheap agents do the volume, strong agents do the judgment.** Specs and
implementation fan-out run on Haiku; TDDs (the unapproved contract every worker
builds against), Reflect, bounded judgment on existing code, and escalated
logic-bug retries run on Sonnet; orchestration, decomposition, reconciliation,
and fresh-context QA run on Opus. Reaching for the strongest model everywhere
defeats the purpose of a horde.

**Explicit run modes (`explore` vs `ship`).** Every spec declares `Mode: explore`
(thin happy-path prototypes, `prototype-first` deferrals active) or `Mode: ship`
(production boundary TDDs, deployed-runtime smoke, and merge gating via stack
overlays).

### It improves itself

![A four-step cycle - run, log, diagnose, amend - with a Stop hook prompting the
move from log to diagnose, and a red gate blocking the return from amend labelled
"repeated failure only, never a one-off"](assets/self-improvement-loop.webp)

Runs append to `.hordev/run-log.md`. A `Stop` hook notices when the log has
grown and asks whether anything should change a skill. The bar is deliberately
high: amend on a repeated failure, never on a one-off. `improving-hordev` maps
symptoms back to the right target — universal rules to `SKILL.md` (capped at
200 lines in CI), stack traps to `overlays/`, and repeated mechanical
prohibitions to `hooks/`.

Failures are counted by class across every project that has run hordev, not
per log, so the same mistake in two codebases counts as the repeat it is. And
it stops: once the ten most recent runs, across at least three projects, repeat
no failure class, the hook says so once and goes quiet. It wakes by itself if a
class starts recurring again. `HORDEV_REFLECT=on` or `off` overrides it.

### It talks like a horde

![A Claude Code session - the user ends a feature request with "for the horde!",
and Claude answers "For the horde!" before loading the using-hordev skill and
starting work](assets/hordev-voice.webp)

The skills drop the occasional orcish line — "Zug zug" taking the job, "For the
Horde!" when a wave dispatches, "Work complete!" when the tree comes back
together. It is a running joke with rules: conversational output only, never two
messages in a row, and never on top of bad news. Specs, TDDs, commit messages,
and QA findings stay clean, because those outlive the joke.

## Install

In Claude Code, add this repository as a plugin marketplace, then install from
it:

```
/plugin marketplace add heffrey/hordev
/plugin install hordev@hordev
```

The entrypoint skill loads itself at session start, so there is nothing else to
configure. Restart the session after installing.

Requires `bash`. Nothing else.

## Status

Stable. Version 0.9.0.

hordev uses semantic versioning from 1.0.0. [What 1.0 promises](#what-10-promises)
lists what will not change inside 1.x.

Four hooks run inside Claude Code sessions:

- `SessionStart`: `session-start.sh` injects the entrypoint skill.
- `PreToolUse`: `subagent-guard.sh` stops a subagent from running git that
  writes, calling `EnterWorktree`, or writing a file its wave does not own.
- `SubagentStop`: `subagent-stop.sh` sends a worker back once if it stopped
  before doing any work, or left a stub marker in a file it reports on. An agent
  that was only asked to read is left alone.
- `Stop`: `reflect.sh` blocks once when a run log has grown, then stays quiet
  behind its `stop_hook_active` guard. It waits while a wave is open, and does
  not ask when the session has already sent out its Reflect agent. It reads the
  main checkout and every worktree git has registered, wherever it lives, and
  counts all worktrees of one repository as one project.

### What the hooks block, and when

The guard and the stop gate act only while a wave is open. The orchestrator
opens one with `check-dispatch.sh open` before it dispatches and closes it with
`check-dispatch.sh close` after reconcile. The marker is
`.hordev/dispatch/.active`. With no open wave, or in the main session, both
hooks do nothing. The saved prompts of a finished run do not turn them on.

While a wave is open, the guard denies a subagent:

- git that writes: `add`, `commit`, `checkout`, `reset`, `push`, `rebase`,
  `stash` (except `list` and `show`) and the rest of that family. It also looks
  inside `bash -c`, `$(...)` (in a heredoc too), `xargs`, `sudo` and
  `find -exec`. The commands it is tested on are in
  `tests/fixtures/guard-denied.tsv` and `guard-allowed.tsv`. A `git fetch` that
  writes no local branch is allowed, and so are dry runs and read-only forms
  such as `git status`, `git diff`, `git stash list` and `git tag -l`.
- `EnterWorktree`.
- A write to a file that no prompt in the wave lists under `OUTPUT`, including
  the main checkout and other worktrees of the same project.

The guard is a guardrail, not a sandbox. It cannot tell one agent from another,
so it lets an agent write a file that a different agent in the same wave owns.
Among what it misses: aliases, git that another program runs (a script, `make`,
`gh pr checkout`), git held in a variable, commands a shell reads from a pipe or
a heredoc, and files written through Bash. It stops the mistakes agents make, not
an agent set on getting around it.

The stop gate reads the worker's transcript. One that called no editing tool and
ran nothing but commands that read, such as `ls` and `grep`, is sent back whatever
it says, unless it states that it is BLOCKED, what it needs, or that nothing needed
changing. After any other command, a test run for example, its last message
decides; a plan often gets through then, and `horde-qa` is what catches it. An
agent whose prompt lists no file under `OUTPUT` is not judged, nor is one that is
told to check what another agent was asked to do.

`HORDEV_GUARD=off` turns off both subagent hooks. It is the only value the
variable takes. `HORDEV_REFLECT=off` silences reflection.

### Tests

`tests/run.sh` runs every test file in `tests/` against fixtures: the hooks, the
scripts beside the skills, skill line and word budgets, and overlay links. It
takes about a minute. `evals/run-evals.sh` runs fresh-model scenarios from
`evals/scenarios/`. `evals/live-hooks.sh` runs the hooks against real headless
sessions; run it by hand before releasing a change to `hooks/`.

The self-improvement loop has closed on its own output: the amendments in 0.4.0
came from a run logged in `.hordev/run-log.md`, and 1.0.0 was built by a hordev
run on this repository. Skill wording keeps changing as runs falsify it.

## What 1.0 promises

Breaking any item below needs a new major version. Adding to one needs a minor
version.

- **Artifact paths in a project:** `.hordev/specs/`, `.hordev/tdds/`,
  `.hordev/assumptions.md`, `.hordev/dispatch/<task>.md`,
  `.hordev/dispatch/.active` and `.hordev/run-log.md`.
- **The run log:** a five-field entry, and its failure classes. A class may be
  added. It is never renamed or removed.
- **The dispatch prompt:** its `WORKTREE:` line and its `OUTPUT` block. A prompt
  that 1.0 accepts is read the same way in every 1.x; one that it refuses may be
  accepted later. The block is a line that starts with `OUTPUT`, then one path or
  glob per bullet. The next heading ends it, which is a line that starts with `#`,
  `**`, `---` or two capitals, and so does any other line that is not blank or
  indented.
  - A path is relative to the worktree, or absolute inside it, and is written as it
    is on disk. One that holds a space or a comma goes in backticks.
  - `*` stays inside a directory, `**` crosses directories, and `?` is any one
    character but `/`. A folder ends in `/`, which means everything below it.
  - A note may follow the path after ` — `, ` -- `, ` (` or ` #`.
- **Environment variables:** `HORDEV_HOME`, `HORDEV_REFLECT`,
  `HORDEV_CONVERGE_RUNS`, `HORDEV_CONVERGE_PROJECTS`, `HORDEV_GUARD` and
  `HORDEV_ID_IGNORE`.
- **Files in `~/.claude/hordev/`:** `runs.md`, `reflected`, `dormant`, and
  `~/.claude/hordev/proposed-amendments.md`, where Reflect writes its proposals.
- **Skill names and four scripts:** the skill names, and the names, arguments
  and exit codes of `check-dispatch.sh`, `check-ids.sh`, `validate-run-log.sh`
  and `tally-classes.sh`. The comment at the top of each script lists them.

Not promised: the wording of a skill, the contents of `overlays/`, hook
internals, the scenarios in `evals/`, and `~/.claude/hordev/counted`, a cache
you can delete. Those change in minor and patch releases.

## License

MIT. See [LICENSE](LICENSE).

Derived in part from [superpowers](https://github.com/obra/superpowers) by
Jesse Vincent, used under the MIT License.
