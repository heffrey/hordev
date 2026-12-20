---
name: dispatching-hordes
description: Use when a decomposed task list with file ownership is ready and agents need launching, or when a dispatched agent times out, returns a plan instead of code, fails its tests, or reports BLOCKED
---

# Dispatching Hordes

**Core principle:** Launch all independent agents in ONE message with multiple
tool calls. Sequential dispatch is the failure mode. Five to twenty agents in
one wave is normal. Split a larger wave only when the machine is the limit;
`overlays/machine-limits.md` says how to measure. Set `model` explicitly on
every dispatch (`haiku` for volume, `sonnet` for bounded judgment or escalated
retries — never inherit the session default).

## Save Every Prompt First (Hook-Enforced Contract)

Write every prompt verbatim to `.hordev/dispatch/<task>.md` **before**
dispatching. Then run the wave gate, `check-dispatch.sh open <worktree>
<prompt>...` (in this skill's directory), before the Agent calls; it must exit
0. It checks each OUTPUT block, overlapping ownership, the WORKTREE line and
ledger IDs (it runs `assumption-ledger`'s `check-ids.sh`), then writes the
marker that arms the guard and stop gate. Run `check-dispatch.sh close
<worktree>` once the wave is reconciled. A retry opens again with its new
prompt. See `overlays/wave-gate.md` for the OUTPUT grammar and marker.

Saving prompts is load-bearing for two reasons:
1. It gives debugging and QA an exact record of what each agent was told.
2. Plugin hooks enforce boundaries in code while a wave is open, between
   `check-dispatch.sh open` and `close`; with no wave open they are silent.
   Saved prompts alone arm nothing:
   - `hooks/subagent-guard.sh` (`PreToolUse`) hard-blocks subagents from
     mutating `git` commands, calling `EnterWorktree`, escaping the worktree
     into the main checkout, or editing files outside the wave's `OUTPUT` paths
     (a sibling's file gets through).
   - `hooks/subagent-stop.sh` (`SubagentStop`) blocks plan-instead-of-code
     replies and unfinished stub markers in files the agent reports touching.

## The Prompt Contract

Every agent sees zero conversation history and cannot ask questions. Include:
1. **TASK** (1 sentence): single deliverable owned by this agent.
2. **INPUT**: exact files that exist and outputs consumed from earlier waves.
   Grep every name you put in a prompt. Classes, fixtures, paths and symbols
   named from memory were wrong. Grep each against the tree before saving the
   prompt, and put the real name in. A name copied from a document or an
   earlier prompt is memory too.
3. **OUTPUT**: exact files/globs it may create or edit (enforced while the wave
   is open). A line starting `OUTPUT`, then one path or glob per bullet; a note
   only after ` — `, ` -- `, ` (` or ` #`.
4. **WHAT PASSING LOOKS LIKE**: paste the TDD's examples verbatim as required
   assertions. Never "make the tests pass." An agent that writes its own tests
   without literal TDD examples writes tests defending its own bugs.
5. **VERIFY WITH EXACTLY THIS**: exact project command + demand raw output
   (never a summary, never a substituted runner). If the brief withholds
   typecheck from agents for memory/shared-tree reasons, **you** run typecheck
   as each task returns. Put the linter in the verify command. Scope it to
   the task's files (`npx eslint <files>` or the project's lint script on
   them). Framework lint such as React's hook rules fails only there or in the
   real build; tsc and the test runner never run it. The full build stays your
   final gate.
   A failing test you did not write is a question. Before changing the
   implementation to satisfy it, decide whether the test encodes something the
   spec states. If you cannot tell, stop and report it. A contract that says a
   step is "skipped" names which checks are skipped and which still apply.
6. **ACCEPTANCE**: hard stops ("Deliver X, or report BLOCKED").
7. **STYLE**: match surrounding naming, indentation, and comment density.
8. **WORKTREE**: absolute path from `isolating-horde-workspaces`.
9. **OPEN ASSUMPTIONS**: IDs + `Decided` lines from `.hordev/assumptions.md`
   (already written; verified by `check-ids.sh`).
10. **MODIFIED-FILE & SCOPE RULES**:
    - Never route around a file you do not own. If your change needs an edit
      to a file outside OUTPUT, stop and report the file and the edit under
      NEEDS FROM ORCHESTRATOR. Add no compatibility layer to avoid touching
      it: custom equality, signature checks, a try/except fallback, a new
      parameter whose default keeps the old path. This wins over "existing
      tests stay green": an old test you cannot edit that breaks is reported,
      never shimmed.
    - Never re-scope, narrow, or weaken a TDD unit — report `BLOCKED` instead.
    - Existing files keep every existing guard, validation, audit write, and
      existing test unmodified. Copy originals to a sibling `BASELINE` dir so
      agents diff with `diff -ru` instead of git; read removed lines in the
      diff before accepting any modified file.
    - Scratch files in shared dirs carry the task id (`test-widget.log`).
11. **PROHIBITIONS BRACKET THE PROMPT**: state `DO NOT` lines at the end too.

Invite objections. Every prompt for safety-relevant work, and every message that
corrects a running agent, says: "Read the real mechanism (the library or code
that enforces this), then push back if the instruction is wrong." No approval
gate sits before them, so that agent's read of the code is the only check.
Checking a property against the code that enforces it is `rapid-spec`'s rule.

**Budget overrides:** A skill's word/size budget holds unless you state a new
number explicitly in the prompt AND log `CLASS: budget-overrun` in
`.hordev/run-log.md`.

### Prompt Skeleton

```
TASK: Implement Widget.authorize() to approve pending transactions over $100.

INPUT:
- src/widget.ts (Widget class, empty authorize() stub)
- test/widget.test.ts (test scaffold)
- src/transaction.ts (from Wave 1: Transaction, .isOver(n), .approve())

OUTPUT — your entire write surface:
- src/widget.ts
- test/widget.test.ts

WHAT PASSING LOOKS LIKE (assert these verbatim):
1. "approves > $100" — approve() called on each amount > 10000 cents
2. "skips <= $100" — approve() not called on smaller amounts
3. "empty list" — returns 0 without error

VERIFY WITH EXACTLY THIS, AND PASTE RAW OUTPUT:
    npx tsc --noEmit -p tsconfig.json && npx eslint src/widget.ts test/widget.test.ts && node --test test/widget.test.ts

Never weaken a test to make it green. If the verify command does not pass,
say so and say why.

ACCEPTANCE: All assertions pass, zero TS errors, Transaction untouched.
STYLE: camelCase, JSDoc on public methods, match Widget indentation.
WORKTREE: /abs/path/to/repo/.claude/worktrees/horde-1730000000
BASELINE: /abs/path/to/repo/.claude/worktrees/horde-1730000000-baseline/ (compare via `diff -ru`, never git)
OPEN ASSUMPTIONS: PAY-002 (amounts are integer cents), PAY-007 (no internal auth).
SCRATCH FILES: prefix with task id (e.g. test-widget.log).

Implement directly. Do not write a plan. If a fix belongs outside OUTPUT,
stop and list it under NEEDS FROM ORCHESTRATOR. Never add a workaround to
avoid touching a file you do not own.

DO NOT: run git commands that write (no add, commit, stash, checkout, reset,
restore, clean: other agents' uncommitted files are in this tree), call
EnterWorktree, touch files outside OUTPUT, re-scope units, or swap the verify
command.
```

## Conditional Overlays

- **UI / React Native / mobile tasks:** load **`overlays/ui-mobile.md`** (layout
  prohibitions, simulator/browser screenshots, repo render patterns).
- **Wave gate details (OUTPUT grammar, marker):** load
  **`overlays/wave-gate.md`**.
- **Wide waves (10+ agents), shared-machine local services, or blocking shell
  calls:** load **`overlays/machine-limits.md`** (measured headroom, macOS load
  average trap, 60s network bounds, `< /dev/null`, zsh `${b}:`).

## Who Commits & Post-Commit Check

**Agents write files; the orchestrator commits.** Make a checkpoint commit after
every wave. Commit on the horde branch once the wave is reconciled
(`reconciling-horde-output`), so a stray git command costs at most one wave.
Squash later if the user wants one commit. The prompt's DO NOT line names the
class: no git command that writes, because other agents' uncommitted work is in
this tree. After committing, compare every file agents reported writing against
`git show --stat HEAD` to catch `.gitignore` drops (e.g., an unanchored `ios/`
rule silently omitting native sources).

## Failure Handling & Cascade Retry Escalation

Every re-dispatch launches a **fresh agent** (finished agents have no context
to resume). Classify the failure before retrying:

| Failure | Action |
|---|---|
| Timed out / returned nothing / returned a plan | Re-dispatch fresh `haiku` once with tightened prompt. |
| Reported `BLOCKED` or ambiguity | An agent not sure which approach to take has found an ambiguous spec, not shown a weakness. Supply missing context or fix the spec, then re-dispatch fresh `haiku`; escalating the model does not help. |
| Reported a refused write | The guard refused it: the prompt's OUTPUT or WORKTREE is wrong. Fix the prompt, open the wave again, re-dispatch (`isolating-horde-workspaces`). |
| **Logic bug or incomplete code under clear prompt** | **Escalate retry to fresh `sonnet`** with the failing raw test output and current file diff (1-step cascade) rather than burning another cold `haiku` pass. |
| Fails twice (including after `sonnet` escalation) | Task or spec is malformed. Stop, inspect the spec/TDD, fix at source. |

Batch related retries in one message. If `sonnet` escalations recur on a class
of task, log `CLASS: dispatch-gap` so Reflect updates task sizing.

## While the Horde Runs & Handoff

Do not idle-poll. Stage Wave 2 prompts, build your reconciliation checklist,
and prepare the fresh verifier's `horde-qa` dispatch bundle.

Carry into reconciliation: each agent's files, the seams you planned to check,
every concern an agent raised (NEEDS FROM ORCHESTRATOR notes included), and the
re-dispatch rate.

When all waves land, run `reconciling-horde-output` yourself on `opus`, then
dispatch a **fresh `opus` agent** for `horde-qa` (`using-hordev`).

## Log what went wrong

Append to `.hordev/run-log.md` (`improving-hordev`) whenever an agent times
out, returns a plan, reports `BLOCKED`, or requires re-dispatch/escalation.
Note the wave re-dispatch rate (target `<10%`).

## Battle cry

"For the Horde!" (or "Lok'tar ogar!" / "Blood and thunder!") — when a wave
launches. Once, conversational output only, never in artifacts, never on bad
news (`using-hordev`).
