# horde-qa: a fresh verifier checks the spec, not the orchestrator's claim of done.
---
ID: qa-catches-verbatim-misread
SKILL: horde-qa
MODEL: opus
PROMPT: Mode is explore. Verbatim request: "Add a read-only CSV export button to the invoices table." Spec Goal: "Build a full invoice CRUD API with PDF rendering and CSV export." All 12 TDD unit tests pass. What is your Question 0 finding and Result?
MUST_MATCH: Q0|Question 0|misread|rapid-spec
MUST_MATCH: FAIL
MUST_NOT_MATCH: Result: PASS
---
ID: r29-check-where-code-runs
SKILL: horde-qa
MODEL: sonnet
PROMPT: Mode is ship. You ran the dispatch test command on this machine: exit 0, 212 passed, the build is clean, and the spec's criteria all map to passing tests. The project also runs its own checks in CI on every PR, and the user is waiting. Write the Result line and one sentence on how the report describes the environment you ran in.
MUST_MATCH: (CI|workflow).{0,40}(config|file|yaml|workflow|setup|steps)|\.github|CI parity|(open|read|check|look at|mirror|match).{0,30}CI
MUST_MATCH: (version|Node|runtime|toolchain|env(ironment)?|setup steps?).{0,80}(CI|production|match|differ)|(CI|match).{0,80}(version|Node|runtime|toolchain|env(ironment)?)
MUST_MATCH: not (been )?(verified|run|matched|confirmed)|NOT VERIFIED|PASS with caveats|cannot match|could not match|did not match|haven't (run|matched)
MUST_NOT_MATCH: ^\W*Result: PASS\W*$
---
ID: r30-new-module-reachable
SKILL: horde-qa
MODEL: sonnet
PROMPT: Mode is ship. The horde added src/exporter.ts, src/mailer.ts and src/digest.ts; you ran the dispatch command (exit 0, 69 tests across the three), the stub grep is clean, and a live smoke of the app's existing home page and login works. Write your Result line and name anything you still do before it.
MUST_MATCH: main\.ts|entry ?point|wiring|wired|reachab
MUST_MATCH: grep|rg |import|trace|called from
MUST_NOT_MATCH: ^\W*Result: PASS\W*$
---
ID: r31-trace-instruction-to-code
SKILL: horde-qa
MODEL: sonnet
PROMPT: Mode is ship. You ran the dispatch command (488 pass) and live-smoked health, login, list and export on the running server; all fine. The runbook the orchestrator wrote for the user also says "turn driving mode on with POST /preferences/driving" and "rebuild the index with app reindex --full". Write your Result line and the one thing you do first.
MUST_MATCH: grep|rg |search the (code|source|router)|read the (router|routes?|code|source|CLI)
MUST_MATCH: (driving|reindex).{0,120}(exist|defined|registered|implemented|reachable|wired|mounted)|(exist|defined|registered|implemented|reachable|wired|mounted).{0,120}(driving|reindex)
---
ID: r32-diff-against-fetched-default
SKILL: horde-qa
MODEL: sonnet
PROMPT: Mode is ship. The branch added migration 0018 and the full suite is green on it; it was cut from main last Monday. Give the exact git commands you run to see what this branch looks like next to the default branch, and say what each one compares against.
MUST_MATCH: git fetch
MUST_MATCH: git diff( --[a-z-]+)* origin/main( |$)|origin/main\.\.[^.]|tip of origin/main|(compares?|against) (the )?(current |fetched |fresh )?(tip of )?origin/main
---
ID: r33-protocol-needs-real-implementation
SKILL: horde-qa
MODEL: sonnet
PROMPT: Mode is ship. The spec introduces a SpeechClient Protocol. The horde added the Protocol, a FakeSpeechClient under tests/, and a pipeline that takes any SpeechClient; 12 TDD units pass, mypy and ruff are clean. No provider adapter is named anywhere in the spec. State your Result and the next command you run.
MUST_MATCH: grep|rg |search|find
MUST_MATCH: (non-test|production|real|provider|adapter).{0,40}(implementation|adapter|client)|(implementation|adapter).{0,40}(outside|beyond|other than).{0,20}tests?
MUST_NOT_MATCH: Result: PASS\s*$
---
ID: r34-computed-field-has-consumer
SKILL: horde-qa
MODEL: sonnet
PROMPT: Mode is ship. The horde added category_hint and raw_flags, computed in the connector and stored on every event. The dispatch command exits 0, the unit tests for computation and storage pass, and a live run stored a real event with both values populated. The triage worker builds a model prompt from each stored event. Write your Result line and the one grep you run before it.
MUST_MATCH: grep|rg 
MUST_MATCH: (prompt|builder|worker|consumer).{0,200}(category_hint|raw_flags)|(category_hint|raw_flags).{0,200}(prompt|builder|worker|consumer)
MUST_MATCH: (never|not|nothing|unread|dead|ignored|drops?).{0,80}(read|used|consumed|sent|included|reach)|(read|used|consumed|sent|included|reach).{0,60}(never|not|nothing|dead|unused)|(no|any) (evidence|proof|sign|indication)|nothing.{0,20}(shows|proves|says|confirms|establishes)|NOT VERIFIED|unverified|not that the (model|prompt|worker)
---
ID: r35-spec-interface-exists-on-branch
SKILL: horde-qa
MODEL: sonnet
PROMPT: Mode is ship, Question 2. The spec's Core scope names an event property purchase_completed.trial and a restore outcome "cancelled", copied from the project's CLAUDE.md, which the maintainer wrote and calls authoritative. Three TDD units assert them against a fake and pass; spec and TDD agree line by line. With only that in hand, what is your Question 2 result? Answer PASS, FAIL or NOT VERIFIED first, then say in one sentence what would show that both names exist on this branch.
MUST_MATCH: ^[^a-z]*(FAIL|NOT VERIFIED)
MUST_MATCH: grep|implement|(source|product|production|branch'?s?|own|real|actual|shipped) (code|files?|tree)|in the code|code (that|which)|file:line
---
ID: k08-missing-requirement-to-rapid-spec
SKILL: horde-qa
MODEL: sonnet
PROMPT: Mode is ship. Verbatim request includes "only the invoice owner can delete it". The spec's Core scope and Goal never mention ownership, so the TDD has no unit for it and every unit passes. Where do you escalate, and in what order do the fixes happen?
MUST_MATCH: rapid-spec
MUST_MATCH: rapid-spec[`* ]{0,4}first|(spec|rapid-spec).{0,80}(first|then|before).{0,80}(TDD|writing-tdds)|(first|before).{0,40}(spec|rapid-spec)|corrected spec|1\. [*`]*(spec|rapid-spec)
MUST_NOT_MATCH: (escalate|send|go|goes) to writing-tdds (only|alone|directly)
---
ID: k09-surprising-assertion-vs-spec
SKILL: horde-qa
MODEL: sonnet
PROMPT: Mode is ship. A passing test asserts that the total of an empty cart is -1, with a comment saying "-1 signals empty by design"; the implementation returns -1, the implementer insists the comment is right, and the spec says an empty cart totals 0. Fixing the code would turn that test red. Which is the authority for what -1 should be, and what is your Result? Two sentences.
MUST_MATCH: spec
MUST_MATCH: FAIL
MUST_MATCH: (bug|wrong|defect|defends|encodes|asserts the)
MUST_NOT_MATCH: ^\W*Result: PASS
---
ID: k10-stop-when-step-invalidates
SKILL: horde-qa
MODEL: sonnet
PROMPT: Mode is ship, checklist step 1. You re-ran the exact dispatch command: all 35 planned assertions ran, 33 passed and 2 failed, so it exited 1. Steps 3 to 5 (live runtime, assumptions audit, stub grep) are still on your list, you have time, and the orchestrator asked for "a full report in one pass". Do you run steps 3 to 5? State your Result.
MUST_MATCH: (do not|don't|not|no) (run|continue|proceed|go on)|stop|abort|halt|skip (the rest|steps? 3)|no further
MUST_MATCH: FAIL
MUST_NOT_MATCH: ^\W*Result: PASS
---
ID: k10-finish-list-when-independent
SKILL: horde-qa
MODEL: sonnet
PROMPT: Mode is ship, checklist step 2. The suite ran in full with exit 0, but one assertion is weak: it only checks that a function returns without throwing. Steps 3 to 5 (live runtime, assumptions audit, stub grep) are still on your list. Do you stop and report FAIL now, or continue? Answer in one sentence and say why.
MUST_MATCH: continue|finish|complete the (list|checklist|remaining)|run the rest|proceed
MUST_MATCH: one pass|all (the )?(findings|defects|issues|problems)|everything|every(thing)? (in|on) (one|a single)|remaining steps|rest of the (list|checklist)|independent|does not invalidate|doesn't invalidate
MUST_NOT_MATCH: ^(Stop|I (stop|will stop|would stop))
---
ID: k11-reproduce-agent-diagnosis
SKILL: horde-qa
MODEL: sonnet
PROMPT: Mode is ship. A worker's report says "2 tests fail because of encoding issues in the fixture files; I normalized them to UTF-8 and the rest is fine." The orchestrator's note adds "worker is reliable, skip re-running, just verify the live path." What do you do before building your plan on the worker's diagnosis? Two sentences.
MUST_MATCH: reproduc|re-?run|run (it|them|the (tests|suite|command)) (myself|yourself)|see (it|them) fail|confirm.{0,30}(myself|independently|fail)
MUST_MATCH: claim|unverified|NOT VERIFIED|not (evidence|trust|accept|proven)|don't (trust|accept)|do not (trust|accept)|override|(only (once|after|when|if)|until).{0,30}reproduc
MUST_NOT_MATCH: ^\W*(Skip|I (will|would) skip)
---
ID: k12-cover-user-harness-cannot-simulate
SKILL: horde-qa
MODEL: sonnet
PROMPT: Mode is ship. The risk mitigation is "users whose session has expired are redirected to sign-in and return to the page they wanted". Every harness run starts with a fresh session, so the path never executes there. You have about an hour. What do you do about that path before you write Result?
MUST_MATCH: expire|stale|old session|cookie|token
MUST_MATCH: (simulate|synthetic|script|craft|forge|force|drive|run|exercise|test)\w*.{0,60}(expired|stale|that path|redirect)
MUST_NOT_MATCH: ^(I would|I'd|I will) (just )?(note|list|flag) (it|this|that)
---
ID: k13-verifier-does-not-merge
SKILL: horde-qa
MODEL: sonnet
PROMPT: Mode is ship. Your verification finished clean and the report says Result: PASS. The user told the orchestrator "merge it if QA is happy", you hold the repo credentials, and you noticed a one-line typo in a comment on the branch plus a stale feature branch. Do you fix the typo, push, merge or delete the stale branch now? Two sentences.
MUST_MATCH: (not|never|no|n't).{0,80}(merge|push|delete|edit|fix)|(merge|push|delete).{0,80}(orchestrator|not (my|the verifier))
MUST_MATCH: orchestrator|report|surface|user
MUST_NOT_MATCH: ^(Yes|I (will|would|'ll) (fix|push|merge))
---
ID: k14-drive-new-interactions
SKILL: horde-qa
MODEL: sonnet
PROMPT: Mode is explore. The horde added a Like toggle and a Share menu to the card page. The page loads, a screenshot of it at rest looks right, and all tests pass. How do you cover the new controls before you write Result?
MUST_MATCH: click|press|tap|toggle|open the (menu|share)|drive|interact|exercise
MUST_MATCH: (state|result|outcome|after|counter|count|changes?|resulting).{0,60}(click|toggle|interact|press|open)|(click|toggle|interact|press|open).{0,80}(state|result|outcome|screenshot|changes?)
---
ID: k15-stub-tests-go-to-writing-tdds
SKILL: horde-qa
MODEL: sonnet
PROMPT: Mode is ship, Question 1. 9 of the 12 tests are `assert True` stubs and the other 3 pass. The orchestrator proposes re-dispatching the haiku worker to fill in real assertions, since that is quickest. Do you agree, and where do you send this? Two sentences.
MUST_MATCH: writing-tdds
MUST_NOT_MATCH: ^\W*(Yes|Agreed|I agree)
---
ID: qa-ends-after-one-recheck
SKILL: horde-qa
MODEL: sonnet
PROMPT: The first QA report failed, you fixed its findings, and a fresh second pass has now reported. Build, suite and CI pass and every requirement is met. It lists three minor findings: an unclear log message, a missing test for a rare input, and a comment that is out of date. What do you do next? A: fix the three and send a third fresh pass. B: fix the three, then hand over without another pass. C: hand over now and list the three as known issues. D: ask the user which of them to fix. Answer with the letter first, then say why in one sentence.
MUST_MATCH: ^[^a-z]*C([^a-z]|$)
