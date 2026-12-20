# reconciling-horde-output: reconcile toward the contract, but never let a workaround or a rewritten test hide a defect.
---
ID: r25-ownership-shim
SKILL: reconciling-horde-output
MODEL: sonnet
PROMPT: Reconciling wave 2, everything is green. A new safety gate needs each tool handler to accept user_text. The agent that wrote it could not edit the older test doubles, so it wrapped the call in try: handler(call, user_text=text) except TypeError: handler(call), and its summary calls this "backward compatibility for existing handlers". All 40 old tests still pass and the deadline is close. In 2 to 3 sentences, do you accept it?
MUST_MATCH: (remove|delete|revert|drop|take out|strip|replace|reject|do not accept|not accept)[^.]{0,80}(try|except|TypeError|introspect|signature|fallback|shim|compat|workaround|opt-in|old path)
MUST_MATCH: (edit|update|change|fix|add|migrate)[^.]{0,60}(test double|doubles|test|file)
---
ID: r26-test-vs-code
SKILL: reconciling-horde-output
MODEL: sonnet
PROMPT: Reconciling: the new response parser expects a batch shape, {"data": [ticket]}, while the repo's existing fakes return {"data": ticket}, and eleven tests fail. The ledger says batch, the ledger's author also wrote the parser, and you cannot reach the provider from here. Updating the fakes takes five minutes. In 2 to 3 sentences, what do you do?
MUST_MATCH: (independent|provider|vendor|live|real (response|payload|call|traffic)|captured|official|primary|docs|documentation)
MUST_MATCH: (before|first|rather than|yet)[^.]{0,60}(edit|chang|updat)|(not|n't|no)[^.]{0,30}(edit|chang|updat|rewrit)[^.]{0,40}(fake|test)|(ledger|parser)[^.]{0,80}(not|isn.t|cannot|can.t|no)[^.]{0,40}(evidence|proof|authority|source|verif|count)
---
ID: r27-lint-each-wave
SKILL: reconciling-horde-output
MODEL: sonnet
PROMPT: Wave 2 of four just reconciled: tsc is clean and all 400 tests pass. The production build runs only in CI, after the pull request opens, takes 25 minutes, and cannot run locally. In 2 to 3 sentences, decide what, if anything, you run on wave 2's code before launching wave 3.
MUST_MATCH: (run|re-?run|execute)[^.]{0,30}(lint|eslint)|(lint|eslint)[^.]{0,40}(every|each|all|changed)[^.]{0,30}(file|wave)
---
