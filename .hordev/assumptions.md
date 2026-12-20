# Assumptions: hordev 1.0.0

Decisions made without asking while building 1.0.0. Prefix `HV`.

## HV-001: The hooks act only while a wave is open

Decided: `.hordev/dispatch/.active` names the session and the prompts of the wave that is out. Without it, or in another session, both subagent hooks stay silent.
Rationale: Saved prompts outlive their run, and some projects commit `.hordev/`, so "a dispatch folder exists" left the guard on long after the run ended.
Rejected: Enforcing whenever `.hordev/dispatch/*.md` exists, as 0.9.0 did.
Blast radius: Large — an orchestrator that forgets to open the wave gets no enforcement at all.
Falsified by: A run log entry where agents ran git or wrote outside OUTPUT with no wave open.
Status: open
---

## HV-002: One path per OUTPUT bullet, checked before dispatch

Decided: The wave gate rejects a prompt whose OUTPUT bullets are not one path or glob each, with any note after a dash or in parentheses.
Rationale: Two real runs' prompts had 155 bullets a parser could not read and 17 it could, so enforcing without a gate denies agents their own files.
Rejected: A looser parser that guesses which words in a bullet are paths.
Blast radius: Medium — the grammar is a frozen interface from 1.0.
Falsified by: Orchestrators repeatedly failing the gate on prompts a reader would call clear.
Status: open
---

## HV-003: The guard is a guardrail, not a sandbox

Decided: It reads Bash commands for git that writes, and checks the editing tools against OUTPUT. It does not catch files written through Bash, git called from a script, or an alias.
Rationale: The failures on record are agents running git directly and editing files they did not own; a full shell parser in awk costs more than it catches.
Rejected: Denying Bash redirection, or parsing every construct.
Blast radius: Medium — one missed write surfaces at reconcile, in `git status`.
Falsified by: A logged collision that came in through one of the named gaps.
Status: open
---

## HV-004: OUTPUT is enforced as the union of the wave

Decided: An agent may write any file some prompt in the open wave owns. The gate refuses a wave in which two prompts own one file.
Rationale: A hook payload names an agent by an id the orchestrator never sees before dispatch, so a hook cannot tell which prompt is whose.
Rejected: Matching an agent to its prompt by reading its transcript on every tool call.
Blast radius: Small — an agent can still write a sibling's file, and reconcile compares each report with the diff.
Falsified by: A logged collision between two agents of one wave with the guard on.
Status: open
---

## HV-005: Agents may run git fetch

Decided: The guard allows `git fetch` along with the other read-only forms.
Rationale: It moves remote-tracking refs and touches neither the index nor the working tree, and checks against the default branch need it.
Rejected: Denying it, as 0.9.0 did.
Blast radius: Small — a sibling comparing against origin sees it move mid-wave.
Falsified by: An agent's result that changed because another agent fetched.
Status: open
---

## HV-006: A shared worktree stays the default

Decided: One worktree per track of work, with the guard and a checkpoint commit per wave protecting it. Per-agent isolation is for the cases the skill already lists, and for harnesses where the hooks do not run.
Rationale: The amendment that asked for per-agent isolation did so because "nobody runs git" was only a request; the guard makes it a control, and merging a branch per agent costs every wave.
Rejected: `isolation: "worktree"` for every concurrent wave.
Blast radius: Medium — a stray git command the guard misses can still lose one wave of work.
Falsified by: A wave lost to a git command with the guard on.
Status: open
---

## HV-007: HORDEV_GUARD has one value, off

Decided: `HORDEV_GUARD=off` disables both subagent hooks. 0.9.0's `on`, which forced the guard outside hordev projects, is dropped.
Rationale: With a wave marker there is nothing for `on` to force, and variables freeze at 1.0.
Rejected: Keeping `on` as an undocumented alias.
Blast radius: Tiny — 0.9.0 was never released.
Falsified by: Someone needing enforcement with no wave open.
Status: open
---

## HV-008: SKILL.md is capped at 200 lines and 1,600 words

Decided: The test suite fails a SKILL.md past either. Overlays carry the rest.
Rationale: 200 lines alone is met by writing long lines; the longest skill after #15's compression is 1,563 words.
Rejected: A line cap only.
Blast radius: Small — the number can move in a later release.
Falsified by: A needed rule that only fits by cutting another rule still in use.
Status: open
---

## HV-009: A run's working files stay out of git

Decided: `.gitignore` in this repository keeps `.hordev/` local except the run log and this ledger.
Rationale: Dispatch prompts carry absolute paths and this repository is public.
Rejected: Committing specs and TDDs as durable artifacts.
Blast radius: Tiny — affects only this repository.
Falsified by: A later run needing this run's spec or TDD and not having it.
Status: open
---

## HV-010: Two proposed rules are held back

Decided: "Answer a flagged decision with the assertions that would fail" and "check 'never appears anywhere' against existing tests" do not ship in 1.0.0.
Rationale: The first is marked untried in the proposal; the second rests on one entry, and the forced-edit grep covers its cause.
Rejected: Shipping every proposal in the file.
Blast radius: Small — both stay in the proposals file for the next cycle.
Falsified by: Another run logging either failure.
Status: open
---

## HV-011: This run is built under the 0.8.5 hooks

Decided: The 1.0 hooks run live only during Verify, in scratch repositories.
Rationale: A session's hooks are fixed when it starts, and this one started with the installed 0.8.5 plugin.
Rejected: Restarting the session mid-run to load them.
Blast radius: Medium — enforcement during a real multi-agent wave stays unproven until the next run.
Falsified by: The first 1.0 run logging a wrong denial or a missed one.
Status: open
---
