# Contributing to hordev

hordev is a skills library that improves itself from run logs. Most amendments
come from the self-improvement loop rather than from pull requests, but both
paths are welcome.

## Setup

```bash
git clone https://github.com/heffrey/hordev
cd hordev
git config core.hooksPath scripts/git-hooks   # activates the version-sync pre-commit hook
```

No build step. No dependencies beyond `bash`.

## How skills get amended

The primary path is the self-improvement loop:

1. A run writes failures to `.hordev/run-log.md` in the project.
2. The `Stop` hook notices the log grew and asks for a Reflect run.
3. Reflect (`improving-hordev`) tallies failures by class across all logged
   runs. The bar is repetition: amend on two occurrences, schedule a rewrite
   on three.
4. Reflect proposes edits to `~/.claude/hordev/proposed-amendments.md`. It
   edits no skill directly.
5. The orchestrator applies the proposal to the skill files in this clone,
   runs the tests, and opens a PR.

Contributions that follow the same pattern — a run log entry showing the repeat,
a minimal rule addition — are easiest to review.

## Writing or editing a skill

Skills live in `skills/<skill-name>/SKILL.md`. The frontmatter `description`
field is the only text a model sees when deciding whether to invoke the skill —
write it as a trigger condition ("Use when …"), not a summary of what the skill
does.

See `writing-hordev-skills` for the full authorship rules. The short version:
one skill, one decision point; no approval gates; no machine-specific paths.

## Testing

```bash
bash tests/run.sh              # every tests/*.test.sh, at once; about a minute
bash tests/run.sh reflect      # only files whose name contains "reflect"
bash evals/run-evals.sh --dry-run
```

`tests/run.sh` is dependency-free. It runs every `tests/*.test.sh`: each hook against
fixture projects, every script beside a skill, the skill budgets (at most 200 lines and
1,600 words per `SKILL.md`), overlay links, and the public documents against the
repository (`tests/docs.test.sh`). Run it before committing any change to a hook,
script, skill or test.

### Changing a skill, and proving it

1. **Anchors.** `tests/skill-anchors.txt` has one line per rule, as
   `<skill> | <phrase>`. The suite fails when the owning skill no longer contains the
   phrase. To reword a rule, change its line there in the same commit. To retire a rule,
   delete its line and say why in the commit message. A new rule gets a line.
2. **A scenario that fails without the change.** Add it to `evals/scenarios/<skill>.md`.
   Scenarios are separated by `---`. Each has an `ID`, `SKILL`, `MODEL`, `PROMPT` and
   one or more `MUST_MATCH` patterns. `MUST_NOT_MATCH`, and `WITH` to load an overlay,
   are optional. A pattern must name what only a reader of the rule would say.
   If a generic answer satisfies it, it tests nothing. Run the scenario against the old
   skills with `--skills <dir>` and see it fail, then against the new ones.
3. **The dry run.** `bash evals/run-evals.sh --dry-run` validates every scenario file
   offline. `skills-eval.test.sh` runs it too.
4. **The suite.** `bash tests/run.sh`.

`evals/run-evals.sh [--dry-run] [--skills <dir>] [--jobs <n>] [filter]` runs each
scenario in a fresh `claude -p` session; the filter matches a scenario ID or a skill
name. It uses your Claude Code login, so a full run costs usage.

`evals/live-hooks.sh [plugin-dir]` starts three headless haiku sessions in scratch
repositories: one with a wave open, one with a wave open in auto mode, and one without.
It checks fourteen things, nearly all from what the repositories look like afterwards.
Run it before releasing a change to `hooks/`. CI does not run it.

## Opening a PR

Every skill change that alters behaviour ships as a patch release. The commit
sequence is:

1. Content commits (skill edits, hook changes, new tests).
2. A changelog entry at the top of `CHANGELOG.md` under the new version heading.
   Commit message: `Changelog for x.y.z`.
3. Run `scripts/version.sh x.y.z` to bump the four version files, then commit.
   Commit message: `Release x.y.z`.

PR title: `Release x.y.z: short description`. See `CLAUDE.md` § Releasing for
the full process, including tagging after merge.

## What not to send

- One-off failures: log them, let the loop decide if they repeat.
- Whole-skill rewrites without a run-log justification.
- Changes to the self-improvement threshold or dormancy rules without evidence
  from real runs that the current bar is wrong.
