# hordev

![A horde of orcs and goblins swarming over a half-built structure, hauling beams
up scaffolding and hammering joists, while one larger orc foreman stands apart in
the foreground reading a plan](assets/hordev-horde.webp)

A shared skills library for [Claude Code](https://claude.com/claude-code) and
[Codex](https://developers.openai.com/codex) that trades interviewing for building.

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

![Six stages left to right - Extract, Design, Cut, Swarm, Verify, Reflect -
coloured by model: amber for haiku, indigo for opus, teal for sonnet. Swarm is
split amber-to-indigo. Between Cut and Swarm a single arrow fans out into
sixteen parallel agents and converges again. Caption: haiku does the volume,
opus does the judgment, sonnet reflects](assets/six-stage-run.webp)

| Stage | Skill | Model role |
|---|---|---|
| Extract | `rapid-spec` | volume |
| Design | `writing-tdds` | volume |
| Cut | `decomposing-for-hordes` | orchestration and QA |
| Swarm | `dispatching-hordes`, `reconciling-horde-output` | volume fan-out, orchestration merge |
| Verify | `horde-qa` | orchestration and QA |
| Reflect | `improving-hordev` | bounded judgment |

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
start by a hook.

### The three decisions that define it

**No approval gate.** hordev never asks you to sign off on a spec or a TDD. It
decides, writes them, and starts building. This is the whole speed bet, and it
is why QA is the most important skill in the library — with nobody approving
the design, verification is the only thing between a wrong spec and a wrong
prototype.

**Every question you did not get asked is written down.** Not asking is only
honest if the decision is visible, so each one becomes an entry in
`.hordev/assumptions.md` with its blast radius and how it will be falsified.
You see the open ones at the end of a run. That ledger is the contract that
makes skipping the interview defensible instead of reckless.

**Cheap agents do the volume, strong agents do the judgment.** Specs, TDDs, and
implementation use the volume role; reflection and bounded changes use the
bounded-judgment role; orchestration, reconciliation and QA use the strongest
configured model. [Runtime adapters](docs/portability.md) map those roles to
available models. Claude keeps its Haiku/Sonnet/Opus mapping. Reaching for the
strongest model everywhere defeats the purpose of a horde.

### It improves itself

![A four-step cycle - run, log, diagnose, amend - with a Stop hook prompting the
move from log to diagnose, and a red gate blocking the return from amend labelled
"repeated failure only, never a one-off"](assets/self-improvement-loop.webp)

Runs append to `.hordev/run-log.md`. A `Stop` hook notices when the log has
grown and asks whether anything should change a skill. The bar is deliberately
high: amend on a repeated failure, never on a one-off. `improving-hordev` maps
symptoms back to the skill that probably needs the edit — seam bugs usually
mean the decomposition rules are too loose, agents returning plans instead of
code mean the dispatch prompt contract is weak.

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

Claude hooks require `bash` and standard POSIX tools; Git enables discovery of
external worktrees.

### Codex

The same `skills/` source is packaged for Codex. Run `bin/hordev-codex` from
the project you want to work in, or set `HORDEV_DIR` in a project wrapper. Run
`bin/hordev-codex --install` once first, and again after updating the checkout.
See [portability and launcher setup](docs/portability.md) for installation,
isolation, model configuration, hook trust, and ways to reduce permission prompts.
The Codex launcher additionally requires Python 3.11+ and a compatible Codex CLI.

Review new or updated hooks with `/hooks` before relying on automatic startup
and reflection. The launcher preserves your authentication and permission
settings. It does not bypass hook trust.

## Status

Early. Version 0.8.5.

The skills are written, and both hooks run inside live Claude Code sessions:
`session-start.sh` injects the entrypoint skill at startup, and `reflect.sh`
blocks once on Stop when a run log has grown — in the main checkout or in any
registered Git worktree, including external worktrees — then stays silent behind
its `stop_hook_active` guard.
Growth means an entry it has not asked about before, remembered in
`$HORDEV_HOME/reflected` (runtime-specific user-level defaults); before 0.8.1 it meant a newer file, so checkouts,
merges and worktree copies asked again about entries already reflected on.
Before 0.7.0 it looked only in the main checkout, so it never fired for a run
isolated in a worktree. Since 0.8.0 it also asks for any grown log that fails
`validate-run-log.sh` to be rewritten in format, because a log that cannot be
parsed cannot be counted across runs.
`tests/run.sh` exercises both hooks against fixture projects.

The self-improvement loop has closed at least once on its own output — the
amendments in 0.4.0 came out of a run logged in `.hordev/run-log.md` — but the
library still has not been run across enough different projects to have learned
much. Expect rough edges, and expect these rules to change as real runs
falsify them.

## License

MIT. See [LICENSE](LICENSE).

Derived in part from [superpowers](https://github.com/obra/superpowers) by
Jesse Vincent, used under the MIT License.
