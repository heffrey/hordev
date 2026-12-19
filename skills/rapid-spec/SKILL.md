---
name: rapid-spec
description: Use when a request needs a spec before anything can be built, when requirements are vague and the instinct is to interview the user, or at the start of any hordev run
---

# Rapid Spec: Design at Haiku Speed

Produce a short, complete spec ready for `writing-tdds`. Ask zero questions
unless a decision is irreversible or too costly to guess. Record every
unilateral choice in `.hordev/assumptions.md` (`assumption-ledger`). Hand off
straight to `writing-tdds` — never ask the user to approve the spec.

## Hard Budget: Questions (0–2 max; 0 is the target)

Ask ONLY if:
- **Irreversible or destructive:** wrong choice destroys data or costs real money.
- **Conflicting success criteria:** cannot optimize both and the design turns on it.
- **Disjoint option space:** options diverge so far that guessing wrong wastes
  the whole run (e.g., "CLI or web app?"). "Scope is unclear" does NOT qualify.

Never ask about naming, libraries, file layout, test frameworks, defaults, or
styling — decide and log. **Never block on an answer:** if you ask, state your
default in the same breath and keep building against it.

## Grounding & Pre-Flight Checks

1. **Ground in source, not docs.** Read existing interfaces on the branch being
   built; docs describe unmerged or historical state. Surface source-vs-doc
   disagreements instead of quietly trusting docs.
2. **Probe platform gates early.** Check entitlements, signing identities, API
   keys, paid tiers, and toolchain versions before committing the spec to them.
   Start slow/native builds against the unchanged tree now so toolchain failures
   surface before dispatch. Unavailable gates become a fallback + ledger entry.
3. **Choose unique names against the default branch as fetched now.** Migration
   numbers, ledger prefixes, routes, and env vars can collide with concurrent
   runs; prefer collision-proof forms (timestamps) over next-integer sequences.
4. **Check delta & reading before handoff:**
   - **Delta:** Open every route/page/feature the spec marks missing or present
     on the default branch and classify it: `absent`, `stub` (= absent), or
     `working` (do not rebuild). Scope only the delta.
   - **Reading:** Confirm that building the spec delivers what the verbatim
     request asks for (neither near-empty nor padded with unrequested extras).
     Every added element gets a ledger entry with a reason or is removed.

## Process

1. Read the request and existing source context.
2. Pick the run mode: **`explore`** (prototyping, unknown design, racing) or
   **`ship`** (production repo, hardening, multi-PR workstream).
3. Record unilateral choices in `.hordev/assumptions.md` **before** citing any
   ID (`assumption-ledger` owns the format and `check-ids.sh`). Log only
   decisions a reasonable user might answer differently that change the build.
4. Write `.hordev/specs/<feature-name>.md`, sized to scope:
   - One surface (screen, endpoint, job): 300–400 words.
   - Several surfaces or a new data model: up to 800 words.
   - Past 800 words: split into multiple specs.
   Only the orchestrator raises this budget, out loud (`dispatching-hordes`).
5. **Hand off immediately.** If orchestrator, invoke `writing-tdds` in the same
   turn. If dispatched agent, return the spec path and stop. Never present the
   spec for user sign-off.

## Spec Artifact Format

Path: `.hordev/specs/<feature-name>.md`

Sections (in order):
- **Mode:** `explore` or `ship` (1 line, with brief reason if non-default).
- **The request, verbatim** (quoted, unedited): Exact user words. Never
  paraphrase or summarize; `horde-qa` audits Question 0 against this block.
- **Operating context** (1 line): Team size and product stage so scope and
  infrastructure stay proportional.
- **Goal** (1 sentence): What this builds and who uses it.
- **Core scope** (3–5 bullets): In scope and explicitly out of scope.
- **Key assumptions** (3–5 bullets): Cited IDs already written in
  `.hordev/assumptions.md`.
- **Success criteria** (2–3 testable statements).
- **Main flow** (numbered steps or short paragraph): Happy path.
- **Edge cases** (2–3 bullets): Error handling, constraints, fallbacks.
- **Data shape** (if relevant): Schema, types, or interface signature.
- **Testing strategy** (1 paragraph): What tests matter most; what is deferred.

## Handoff to `writing-tdds`

Pass:
```
Spec: .hordev/specs/<feature-name>.md
Assumptions: .hordev/assumptions.md
Mode: <explore | ship>
```

Do NOT present the spec for approval, offer to refine it on feedback, or wait.

## Red Flags

- "I should ask what they prefer / clarify this tricky edge" → Decide, log, move.
- "I'll show the spec first" → Spec goes straight to `writing-tdds`.
- "My stricter reading shrinks the build to almost nothing, safer" → Misread;
  reread the verbatim request.

## Battle cry

"Work, work." — when the spec is written and nobody got interviewed. Once,
conversational output only, never in artifacts, never on bad news (`using-hordev`).
