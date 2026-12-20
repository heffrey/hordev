---
name: writing-hordev-skills
description: Use when creating a new skill, editing an existing one, or verifying a skill triggers correctly and works standalone
---

# Writing Hordev Skills

A skill is a reference guide — imperative instructions for a model to follow in specific situations. Write once, invoke repeatedly across tasks.

## Description Field Is a Trigger, Not a Summary

Your description is the ONLY text a model sees when deciding whether to load your skill. Make it describe WHEN to use, not WHAT it does.

| Bad | Why | Good |
|-----|-----|------|
| "Handles async test flakiness by waiting for conditions instead of sleep" | Summarizes the approach; agent may stop reading | "Use when tests race, hang, or pass/fail inconsistently" |
| "A guide to writing hordev skills with TDD" | Says what it is | "Use when authoring new skills or editing existing ones" |
| "For state management" | Too vague | "Use when managing shared state across parallel subagents" |

Start with "Use when" and list concrete symptoms or situations. Add keywords an agent would search for (error messages, tool names, symptoms).

**Trigger test:** Ask — "would a model match this description to the situation the skill is for, given only this text?" A description that names the skill's own actions ("extracts", "produces", "dispatches") rather than the user's situation ("when a request needs", "when requirements are vague") fails this test. Rewrite until the trigger situation is the subject.

## File Structure

```
skills/skill-name/
  SKILL.md              # Required: universal rules, <= 200 lines and 1,600 words (CI-enforced)
  overlays/<stack>.md   # Optional: stack/runtime/platform playbooks loaded conditionally
  supporting-file.*     # Optional: reusable scripts (bash/POSIX only)
```

Keep universal rules in `SKILL.md`. Route stack-specific traps (React Native,
Prisma, Playwright, iOS signing, macOS headroom) to `overlays/<stack>.md`, and
route repeated mechanical prohibitions to `hooks/` instead of appending prose.

## Frontmatter

Required: `name` and `description`. Name uses letters, numbers, hyphens only.

```yaml
---
name: your-skill-name
description: Use when [specific triggering condition]
---
```

## Hordev-Specific: No Approval Gates

Hordev prioritizes time-to-prototype. Your skill must not add a user round-trip or checkpoint.

**Test:** Does following your skill require the user to approve output before proceeding? If yes, rewrite it to produce a committable artifact without approval.

Example bad: "Sketch the design, wait for approval, then build."
Example good: "Build the design directly (revise if feedback arrives)."

## Editing an Existing Skill

When a skill fails in production (seen via `improving-hordev`), pick the right target first: universal rule (`SKILL.md`), stack playbook (`overlays/<stack>.md`), or deterministic hook (`hooks/`). Make the smallest change that prevents repetition without pushing `SKILL.md` past 200 lines or 1,600 words.

Add a rule rather than rewriting a section. One rewrite for length dropped two
dozen working rules, and only a rule-by-rule comparison with the old text found
them.

**Red flags:**
- Appending stack-specific anecdotes directly into universal `SKILL.md` files
- Adding multiple new rules at once
- Editing mid-run (wait until task completes)

## Narrow vs. Broad

One skill = one decision point. If your skill covers "decomposing work AND dispatching AND reconciling," split it.

**Test:** Describe your skill in one sentence. If it needs "and," it is two skills.

## Content Structure

```
# Skill Name

## Overview
Core principle, 1–2 sentences.

## When to Use
Concrete situations and symptoms (bullets).
When NOT to use.

## Core Pattern / Quick Reference
Table or list for scanning. Code inline if <50 lines.

## Common Mistakes
What breaks + fixes.

## Red Flags
Signs you are about to violate the skill (discipline skills only).

## Battle cry
The orcish line that fits this skill's moment, and when it earns saying.
```

## Battle Cries

Every skill ends with one, because hordev is a horde and sounds like one. Pick a
line that matches the moment the skill owns — the peon lines for accepting and
grinding, the grunt lines for dispatch and combat, a blessing for a clean finish
— and say when it earns saying. A cry that could sit at the end of any skill is
the wrong cry.

Name the moment it does **not** apply, too. Skills that report failures (`horde-qa`
on a red run, `debugging-in-a-horde` mid-hunt, `assumption-ledger` on a falsified
assumption) must say so explicitly, or the line lands on top of bad news.

Do not invent a new bank. Draw from `using-hordev` § Voice, and add a line there
first if the moment genuinely has no cry.

## Testing Your Skill

- Each skill has its own file, `evals/scenarios/<skill>.md`, with at least one
  scenario.
- `evals/run-evals.sh` runs them against a fresh model. `--skills <dir>` runs
  the same scenarios against another version of the skills; `--dry-run` checks
  the files offline.
- `bash tests/run.sh` checks hygiene: `Use when` triggers, valid `overlays/`
  links, no machine-specific paths.
- `tests/skill-anchors.txt` lists the phrases a skill must keep. A rewording
  that changes one updates that file in the same commit.
- A `SKILL.md` is at most 200 lines and 1,600 words.

Write the scenario for where the skill is weakest. A technique skill gets a
situation its text does not describe. A discipline skill gets pressure: a
deadline, or hours already sunk into the wrong path.

Ask for a closed answer (a letter, KEEP or DROP, a number) when the rule allows
one, so a right reply has one form. Read every failing reply before you change the
skill or the pattern. After each edit to a pattern, run three wrong answers through
it too: if one passes, the pattern is too wide.

## Public Repository

hordev is open source. Skills are read by strangers. No machine-specific paths
(no `/Users/<name>/`, no `/home/<name>/`), no personal references, no assumed
local setup. Use paths relative to the project root, or abstract examples.

## Word Count

Hard cap: **<= 200 lines and 1,600 words per `SKILL.md`**, enforced by `tests/skills-eval.test.sh`.
Concrete decision rules belong in `SKILL.md`; stack playbooks live in
`overlays/`. Remove anything that does not change how a model behaves.

`using-hordev` has a tighter cap. The `SessionStart` hook sends all of it, and
Claude Code cuts a hook's text at 10,000 characters, which would leave the model
the first 2,000 (`tests/session-start.test.sh`).

## Red Flags — STOP Before Writing

| Excuse | Reality |
|--------|---------|
| "I'll test after I deploy" | Deploy untested = deploy broken. Test first. |
| "It's obvious to me" | Clear to you ≠ clear to a fresh model. Test it. |
| "This adds a checkpoint but it's important" | Checkpoints delay prototype. Hordev rejects them. Redesign. |
| "I'm extending an existing skill" | Test the full skill afterward. Changes can break old scenarios. |
| "Editing is too risky" | Untested edits are riskier. Test the failure, make the change, re-test. |

## Battle cry

"Zug zug." — when a new skill is written and its scenarios pass.

Once, at that moment — not every message, and never two messages running. Full
rules in `using-hordev` § Voice: conversational output only, never in artifacts,
never on bad news.
