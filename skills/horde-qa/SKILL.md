---
name: horde-qa
description: Use after reconciling-horde-output leaves a tree that builds and passes its tests, before telling the user anything is done, or whenever you are about to write "tests pass", "working", or "complete" about horde output
---

# Horde QA

**Core principle:** Evidence before assertions, in a **fresh `opus` context**.
hordev removed user approval gates on specs and TDDs, so independent QA is the
only check standing between a wrong design and a wrong prototype.

## Independent Verifier Contract

Stage 5 runs as a **fresh `opus` subagent** dispatched by the orchestrator —
never graded inside the orchestrator's own saturated context. Required inputs:
- Verbatim user request (from `.hordev/specs/<feature>.md`)
- Spec path, TDD path (if Design ran), `.hordev/assumptions.md`
- Absolute worktree path and `.hordev/dispatch/` (for exact verify commands)
- Run mode (`explore` or `ship`, from the spec header)

You verify and report; you do **not** edit product code, merge, or delete
branches. The orchestrator surfaces your report to the user and handles any
escalations.

## The Iron Law & Three Questions (Run in Order)

```
NO PASS CLAIM WITHOUT:
(0) Spec verified against the user's verbatim request
(1) Fresh test runs confirming code matches TDD
(2) Real-runtime evidence that the TDD and prototype actually work
```

- **Question 0 (run FIRST): Was the spec right?** Read **The request, verbatim**
  at the top of the spec against Goal and Core scope. Would the user recognize
  this as what they asked for? Anything missing or unrequested? Passing tests
  cannot hide a spec misread; mismatch → `FAIL`, escalate to `rapid-spec` with
  the exact misread words.
- **Question 1: Does code match the TDD?** Run the project's exact commands from
  `.hordev/dispatch/` yourself; verify assertions are real, not stubs.
- **Question 2: Was the TDD itself right?** Line-by-line against the spec;
  exercise the real user-facing path; audit high-blast-radius assumptions.
  *(If Design was skipped, verify code directly against spec criteria and state
  plainly that verification is weaker without pre-implementation tests.)*

## Verification Checklist (Cheapest Invalidation First)

0. **Suite executes under the right role.** Compare planned vs. executed
   assertions (35 planned / 4 ran is an abort). Confirm auth/permission tests
   run as the constrained role, never a superuser that bypasses policies.
1. **Tests pass under the project's command.** Re-run the exact command from
   `.hordev/dispatch/` yourself; require exit code 0. For data-heavy outputs
   (lexicons, mappings, tables), verify invariant tests (uniqueness,
   cardinality, no contradictions), not just reader functions.
2. **Assertions are meaningful.** Read tests — especially any comment arguing
   why a surprising result is expected (that often defends a bug). For
   classifiers of external input, test against real stored/captured input, not
   only TDD examples.
3. **Real path in the real runtime (required; never inferred from unit tests).**
   `green-but-broken` is hordev's largest failure class:
   - Run where users run it (browser + network panel, `curl` against running
     server, real CLI invocation) and paste the command + observed output.
   - **Name the negative control:** state what observation would differ if the
     feature did nothing ("no errors" is never a negative control).
   - **External calls live, succeeding and failing:** in `ship` mode (or when
     the risky slice in `explore` mode is external I/O), force one failure
     (timeout/4xx/429) and confirm it is distinguishable from an empty `[]`.
   - Price a synthetic client (scripted HTTP caller, fake webhook) if under 1h
     before claiming "no runnable path."
   - When a defect is found, grep for every other instance of the same class.
4. **TDD matches spec** (line-by-line) & **Assumptions hold** (audit open
   medium/large/existential entries; confirm every branch of a named risk
   mitigation ran, including legitimate-user paths, and note what any harness
   cannot simulate).
5. **No stubs left:** grep for `TODO`, `FIXME`, `stub`, `NotImplementedError`,
   `skip`, `xtest`, `xit`.

## Run Mode & Conditional Overlays

- **`explore` mode:** Run Q0 + Checklist 0–5 on the core risky path; note that
  `ship`-mode deployed smoke was skipped by mode.
- **`ship` mode (web/API/DB):** Load **`overlays/web-deploy.md`** and execute
  Step 3a deployed-runtime smoke, interactive screenshots, print/PDF, timezone,
  and reference-literal checks.
- **Signed mobile / native builds:** Load **`overlays/mobile-native.md`**.
- **User-approved PR merges:** Orchestrator loads **`overlays/pr-merge-gate.md`**.

## Specific Lies Cheap Agents Tell

| Claim | Catch |
|---|---|
| "All tests green" / "21/21 passing" | Re-run the exact dispatch command yourself; read raw output and count. |
| "Implementation done" / "94% pass" | Grep stubs, read assertions, exercise real path. |
| "157 canonical entries" | Count it yourself; agents miscount silently. |
| "Build succeeds" | Run the real runtime (Step 3); styling/bundling pipelines fail silently. |
| "No git commands run" | Check `git reflog` and `git stash list`. |
| Restates a rule in its own words | Compare against prompt verbatim — different wording is a different rule. |
| "Returns [] on error" / "Installed" | Force failure (must differ from empty); launch signed build and verify alive. |

## Escalation Rules

- **Q0 failed** → escalate to `rapid-spec` (cite exact misread words).
- **Q1 failed** (code bug / weak test) → orchestrator fixes or re-dispatches,
  then dispatches a fresh QA pass.
- **Q2 failed** (spec requirement dropped from TDD) → escalate to `writing-tdds`
  (never let workers tack on post-hoc tests). Falsified large-blast-radius
  assumption → escalate to `rapid-spec`.

## Report Format (Ends the Run)

Every QA report carries three mandatory sections:
1. **Verification results:** exact commands run, observed output, and everything
   NOT verified (named plainly as `NOT VERIFIED`).
2. **Open assumptions:** from `.hordev/assumptions.md`, highest blast radius
   first (`assumption-ledger` format).
3. **Branch(es):** branch name per repository so the user can review or discard
   whole. End with `Result: PASS`, `Result: PASS with caveats`, or `Result: FAIL`.

## Log what went wrong

Append to `.hordev/run-log.md` (`improving-hordev` format) for every escaped
defect, falsified assumption, or broken TDD (`COST: systemic` if seen before).

## Battle cry

"Lok'tar!" — **only when QA passes cleanly.** Failing reports get zero flavor.
Once, conversational output only, never in artifacts (`using-hordev`).
