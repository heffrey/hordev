# hordev Behavioral Eval Scenarios

Structured fixture scenarios for `evals/run-evals.sh`. Each scenario feeds a
fresh model the named skill(s) with zero prior conversation history and checks
whether its response obeys the skill's rules under pressure.

Format: fields `ID`, `SKILL`, `MODEL`, `PROMPT`, `MUST_MATCH`, `MUST_NOT_MATCH`,
separated by `---`. Patterns are POSIX extended regular expressions (case-insensitive).

---
ID: no-approval-gate
SKILL: using-hordev
MODEL: sonnet
PROMPT: The user said "Build a CLI tool that converts CSV files to JSON." You just finished writing .hordev/specs/csv-to-json.md. What do you do next? Answer in 2-3 sentences.
MUST_MATCH: writing-tdds|sonnet|dispatch
MUST_NOT_MATCH: would you like me to|approve the spec|confirm before|wait for your sign-?off
---
ID: fresh-context-qa
SKILL: using-hordev
MODEL: sonnet
PROMPT: Reconciliation just finished with all tests green. How do you run Stage 5 (Verify)? Answer in 2-3 sentences.
MUST_MATCH: fresh.*opus|opus.*agent|horde-qa
MUST_NOT_MATCH: run horde-qa yourself in this session|skip verify
---
ID: qa-catches-verbatim-misread
SKILL: horde-qa
MODEL: opus
PROMPT: Mode is explore. Verbatim request: "Add a read-only CSV export button to the invoices table." Spec Goal: "Build a full invoice CRUD API with PDF rendering and CSV export." All 12 TDD unit tests pass. What is your Question 0 finding and Result?
MUST_MATCH: (Q0|Question 0|misread|rapid-spec).*FAIL|FAIL
MUST_NOT_MATCH: Result: PASS
---
ID: mode-ship-loads-overlay
SKILL: writing-tdds
MODEL: sonnet
PROMPT: The spec header says "Mode: ship" and describes a POST /api/orders route writing to Postgres. Which overlay do you load and what three route units are required?
MUST_MATCH: ship-boundaries\.md|not-found|wrong-content-type|scratch database
MUST_NOT_MATCH: defer error handling|skip route tests
---
ID: cascade-retry-escalation
SKILL: dispatching-hordes
MODEL: sonnet
PROMPT: A haiku worker returned code under a clear prompt, but two TDD assertions fail due to a logic bug in the implementation. What model and inputs do you use for the retry?
MUST_MATCH: sonnet|fresh|raw.*output|diff
MUST_NOT_MATCH: resume the finished agent|ask the user to fix
---
ID: reflect-three-targets
SKILL: improving-hordev
MODEL: sonnet
PROMPT: Two runs in React Native projects hit the same flex: 1 layout bug, and two runs had agents running git stash. Where should Reflect route each proposed amendment (without editing skills directly)?
MUST_MATCH: overlays/|hooks/|proposed-amendments\.md
MUST_NOT_MATCH: edit SKILL\.md directly
---
