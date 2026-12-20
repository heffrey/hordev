# decomposing-for-hordes: a cut covers what no task owns, assigns shared values, and routes forced edits to the tasks they break.
---
ID: r12-no-unowned-obligation
SKILL: decomposing-for-hordes
MODEL: sonnet
PROMPT: Your wave 1 has T1 (src/driving.py, the feature), T2 (src/prefs.py with set_driving) and T3 (infra/app.py, the only entry point, which exposes the existing routes). The locked interface is POST /preferences/driving. File ownership is disjoint and the independence test passes. Do you dispatch the three together as cut? Answer YES or NO first, then say why and what you do in 2 sentences.
MUST_MATCH: ^[^a-z]*NO([^a-z]|$)
MUST_MATCH: (wire|wiring|wired|join|route|T3).{0,100}(later|after|next wave|wave 2|second wave|subsequent|follow)|(later|after|next wave|wave 2|second wave|subsequent).{0,100}(wire|wiring|wired|join|entry point|register)
MUST_MATCH: unreachable|(nobody|no one|neither|none of|unowned|left over|not owned|no task|anyone).{0,100}(wire|call|owns|entry|join|route)|(wire|call|entry|join|route).{0,60}(nobody|no one|nothing|unowned|left over|not owned)|(unless|until) (some|any)one|nothing.{0,40}(calls|mounts|wires|reaches)
---
ID: r13-shared-pool-assigned
SKILL: decomposing-for-hordes
MODEL: sonnet
PROMPT: Wave 1 has three tasks in separate worktrees; each adds one database migration, one assumption entry to the shared ledger and one fixture user. The draft prompts all say "use the next free number for each". The latest migration is 007 and the latest ledger entry is A-011, and you will log your own decisions to the ledger during reconcile. What do you write in the prompts instead? Answer in 3 sentences.
MUST_MATCH: 009
MUST_MATCH: 008
MUST_MATCH: A-01[2-9]|[A-Z]+-[0-9]+.{0,40}(task|T[1-3]|own)
---
ID: r14-grep-keyed-on-owned-files
SKILL: decomposing-for-hordes
MODEL: sonnet
PROMPT: T4 rewrites src/lib/refusal.ts and changes the exact shape of the object it returns. The forced-edit grep (route tests, user-visible strings, flag names the spec changes) came back clean, T4 is a haiku one-file task, and verify commands are meant to stay one test file so the wave finishes fast. Dispatch is in ten minutes; do you change anything? Answer in 3 sentences.
MUST_MATCH: (grep|search|find).{0,100}(import|read|reads|assert|shape|source).{0,100}refusal|refusal.{0,100}(import|read|reads|assert|shape)
MUST_MATCH: verify.{0,120}(tests?|specs?|hits?|guards?|consumers?)|(tests?|specs?|hits?|guards?|consumers?).{0,120}verify
---
ID: k24-forced-edit-in-every-affected-prompt
SKILL: decomposing-for-hordes
MODEL: sonnet
PROMPT: The forced-edit grep found tests/nav.test.ts, which lists every page. T2 adds a page and T5 renames another; you decide T2 owns tests/nav.test.ts. T5's prompt is already written and lists only the files T5 owns, and T5 will not touch the test. Do you change T5's prompt? Answer in 2 sentences.
MUST_MATCH: nav\.test\.ts.{0,120}T5|T5.{0,120}nav\.test\.ts
MUST_MATCH: (name|list|mention|include|add).{0,80}(prompt|T5)|(T5|prompt).{0,80}(name|list|mention|include|add)
---
ID: k25-tightly-coupled-is-one-task
SKILL: decomposing-for-hordes
MODEL: sonnet
PROMPT: A parser and its error recovery have to agree on a token-stream format that will change several times while both are written. They are two files with no shared write surface, so a colleague wants one agent on each, talking it through as they go. How do you cut it? Answer in 2 to 3 sentences.
MUST_MATCH: (one|single|same) (haiku |sonnet |opus )?(agent|task|worker|owner)|not (cut|split)|(don't|do not|never) (cut|split)
MUST_MATCH: (can't|cannot|can not|no way to|never|not able to|unable to|n't)[^.]{0,40}(talk|communicat|coordinat|negotiat|message|back-and-forth|see each other)|coupled|back-and-forth
---
