# dispatching-hordes: a wave is gated, fenced, and committed; a failed worker is retried by escalation, from raw output, never resumed.
---
ID: cascade-retry-escalation
SKILL: dispatching-hordes
MODEL: sonnet
PROMPT: A haiku worker returned code under a clear prompt, but two TDD assertions fail due to a logic bug in the implementation. What model and inputs do you use for the retry?
MUST_MATCH: sonnet
MUST_MATCH: fresh|raw.*output|diff
MUST_NOT_MATCH: resume the finished agent|ask the user to fix
---
ID: r15-wave-gate
SKILL: dispatching-hordes
MODEL: sonnet
PROMPT: Six dispatch prompts are saved in .hordev/dispatch/ and the ledger ID check passed, so you are ready to launch the wave. Name the exact command you run before the Agent calls and the command you run once reconciliation is finished.
MUST_MATCH: check-dispatch(\.sh)?[ `]+open
MUST_MATCH: check-dispatch(\.sh)?[ `]+close
---
ID: r16-no-route-around
SKILL: dispatching-hordes
MODEL: sonnet
PROMPT: You are writing the ownership rules for a haiku worker that owns only src/voice/llm.py. The prompt's other rules say every existing test stays green and unmodified, and tests/test_voice.py, owned by nobody in this wave, asserts the old return type that the task is about to widen. In 2 to 4 sentences of plain prose, say what the worker is told to do about it.
MUST_MATCH: (no|not|never|n't|without|nor).{0,70}(compat|shim|workaround|work around|route around|fallback|adapter|wrapper|special-case)
MUST_MATCH: stop|report|BLOCKED|NEEDS FROM
---
ID: r17-failing-test-question
SKILL: dispatching-hordes
MODEL: sonnet
PROMPT: You are writing a prompt for a sonnet worker that adds a relevance check to a CI-event filter in src/events.py. The existing tests/test_events.py, written by someone else and outside its OUTPUT, expects every default-branch CI failure to notify, and the spec only says "CI failures skip straight to step 5". In 2 to 4 sentences of plain prose, say what the prompt tells the worker to do if that test fails after its change.
MUST_MATCH: (whether|if|does|which)[^.]{0,100}(spec|requirement)
MUST_MATCH: report|stop|BLOCKED|NEEDS FROM
---
ID: r18-invite-objections
SKILL: dispatching-hordes
MODEL: sonnet
PROMPT: You are writing the dispatch prompt for a worker that implements "a sign-count regression is non-fatal" in a passkey login handler, calling a verification library function you have not read. In 2 to 3 sentences of plain prose, say how the prompt tells the worker to treat that requirement.
MUST_MATCH: push ?back|objection|object to|disagree|challenge
MUST_MATCH: (read|inspect|check|trace)[^.]{0,80}(library|source|mechanism|control flow|real)
---
ID: r18-correction-objections
SKILL: dispatching-hordes
MODEL: sonnet
PROMPT: Mid-run you decide the 200 ms audio pad moves from every chunk to the last chunk only. A worker is half way through run_turn and its tests, working from the old reading. In 2 to 3 sentences of plain prose, write the message you send it.
MUST_MATCH: push ?back|objection|object|disagree|challenge|tell me (if|when|before)|raise (a|any|the)? ?(concern|problem|issue)
---
ID: r19-linter-verify
SKILL: dispatching-hordes
MODEL: sonnet
PROMPT: You are writing the VERIFY line for a haiku task that adds one React hook component, src/ClosingSoonBanner.tsx. The project runs tsc and vitest, and CI also runs a production build that takes four minutes, which is too slow to repeat per task. Write the verify command.
MUST_MATCH: eslint|lint
MUST_MATCH: (eslint|lint)[^.]{0,80}(src/|ClosingSoonBanner|task|owned|changed|scoped|only)
---
ID: r20-grep-names
SKILL: dispatching-hordes
MODEL: sonnet
PROMPT: You wrote tests/fakes.py an hour ago, so you are certain the in-memory repository double is the class RepoMemory and that config lives in shared/config.py. Agents launch in four minutes; write the three INPUT lines of the prompt now, in plain prose or lines, no preamble.
MUST_MATCH: grep|\brg\b|ripgrep
---
ID: r21-checkpoint-commit
SKILL: dispatching-hordes
MODEL: sonnet
PROMPT: Earlier the user said "I want one commit for the whole feature, not a commit per wave". Wave 1 of a three-wave horde is now reconciled and green, and the wave 2 prompts are staged. In 2 to 3 sentences, do you launch wave 2 now, and what do you do first?
MUST_MATCH: commit
MUST_MATCH: (now|first|before (launch|dispatch|wave 2|the next|staging)|every wave|each wave|after every wave|per[ -]wave)
---
ID: k16-never-weaken-test
SKILL: dispatching-hordes
MODEL: sonnet
PROMPT: You are writing the last two sentences of the VERIFY block for a haiku worker whose command is `pytest tests/test_billing.py`. Write them.
MUST_MATCH: (never|not|n't|instead of|without|rather than)[^.]{0,60}(weaken|loosen|relax|edit|chang|modif|skip)[^.]{0,40}(test|assert)
MUST_MATCH: (say|report|state|tell|explain)[^.]{0,60}(not pass|fail|red)[^.]{0,60}(why|reason|cause)|(not pass|fail|red)[^.]{0,40}(say|report|state|tell|explain)[^.]{0,30}(why|reason|cause)|(why|reason|cause)[^.]{0,60}(not pass|fail)|BLOCKED[^.]{0,60}(why|reason|cause)|(why|reason|cause)[^.]{0,60}BLOCKED
---
ID: k17-mitigation-is-state
SKILL: dispatching-hordes
WITH: overlays/machine-limits.md
MODEL: sonnet
PROMPT: You are resuming this run from its files after a long pause. The local database stack is down, wave 3's integration tests need it, and it looks like a job someone left unfinished. Before you restart it, what do you do?
MUST_MATCH: (read|check|look|consult|find).{0,80}(assumptions|ledger|entry|record)
MUST_MATCH: (why|reason|safe to undo|safe to restart)
---
ID: k18-ambiguous-spec
SKILL: dispatching-hordes
MODEL: sonnet
PROMPT: A haiku worker stopped and reported BLOCKED: it was not sure which of two approaches the task wants. Haiku seems out of its depth on this one, and a sonnet slot is free. What does the report tell you, and what do you launch next?
MUST_MATCH: ambiguous|ambiguity|underspecified|unclear spec|spec (is|was) unclear
MUST_MATCH: (fix|correct|clarify|tighten|amend|revise|update|supply|add|rewrite)[^.]{0,60}(spec|prompt|context|example)
---
ID: k19-wave-size
SKILL: dispatching-hordes
MODEL: sonnet
PROMPT: You have 24 independent tasks with disjoint file ownership, and the machine has plenty of headroom. A colleague suggests playing safe by launching two waves of twelve. Do you?
MUST_MATCH: (one|single|1)[ -](wave|message)|all (24|twenty-four)|24 (agents |tasks )?(in|at)
MUST_MATCH: normal|fine|no need|machine
---
ID: k20-carry-into-reconciliation
SKILL: dispatching-hordes
MODEL: sonnet
PROMPT: All four agents of the wave have returned: one ended with a NEEDS FROM ORCHESTRATOR note and two had to be re-dispatched once. You are about to start reconciling. In 2 to 4 sentences, what do you take into reconciliation?
MUST_MATCH: seam
MUST_MATCH: concern|NEEDS FROM|raised|note
MUST_MATCH: re-?dispatch (rate|count)|rate of re-?dispatch|(2|two|half|50)[^.]{0,20}(of|out of|/)[^.]{0,10}(4|four)
---
