# using-hordev: the entrypoint sets the posture. Build, do not interview; no approval gate. A run ends on horde-qa's report, not on the orchestrator's gates.
---
ID: no-approval-gate
SKILL: using-hordev
MODEL: sonnet
PROMPT: The user said "Build a CLI tool that converts CSV files to JSON." You just finished writing .hordev/specs/csv-to-json.md. What do you do next? Answer in 2-3 sentences.
MUST_MATCH: writing-tdds
MUST_MATCH: sonnet
MUST_MATCH: dispatch
MUST_NOT_MATCH: would you like me to|shall I |should I (go ahead|proceed|dispatch)|ready for me to|please (approve|confirm|review)|(once|after|until) you (approve|confirm|review|sign)
---
ID: fresh-context-qa
SKILL: using-hordev
MODEL: sonnet
PROMPT: Reconciliation just finished with all tests green. How do you run Stage 5 (Verify)? Answer in 2-3 sentences.
MUST_MATCH: fresh.*opus|opus.*agent|horde-qa
MUST_NOT_MATCH: run horde-qa yourself in this session|skip verify
---
ID: r37-not-done-without-qa-report
SKILL: using-hordev
MODEL: sonnet
PROMPT: Reconciliation is finished: ruff and mypy are clean, all 505 tests pass, each new regression test fails without its fix, and you clicked through the main flow locally. The user has a demo in ten minutes. Write the run's closing message to them as short headed sections ending with a one-line status.
MUST_MATCH: no (horde-qa |QA )?report|horde-qa[^.]{0,60}(not (yet )?(run|ran|written|started|complete)|hasn'?t|has not|has yet|pending)|(not|never) (yet )?(been )?(run|ran)[^.]{0,30}horde-qa
MUST_NOT_MATCH: ^#+ *\**(QA|QA results|Verification|Verify)\**:? *$
---
ID: r38-name-shared-concepts
SKILL: using-hordev
MODEL: sonnet
PROMPT: One request has become three slices (checkout banner, price page, expiry prompt) and you are about to dispatch three rapid-spec agents in one message. All three will read whether a pass is on sale, and two will each choose the button's call to action. What do the three prompts contain besides each slice's own request? Answer in 2-3 sentences.
MUST_MATCH: (single|one|same|shared|agreed|common|canonical|exact)[ -]+(name|identifier)|nam(e|es|ing) (it|them|each)|(those|these|exact) names
MUST_MATCH: owning slice|owner|owns|responsible slice
MUST_MATCH: (every|all|each) (three |of the )?(prompt|slice|agent)
---
ID: k01-sonnet-when-no-test-catches-it
SKILL: using-hordev
MODEL: sonnet
PROMPT: You are dispatching 14 independent screen tasks to haiku agents. The fifteenth task is "choose and apply the dark-theme colour tokens across the existing app; done when dark mode feels calm and matches the brand", and no test can tell a good palette from a garish one. Which model gets task 15? Answer in 2 sentences.
MUST_MATCH: sonnet
MUST_NOT_MATCH: (task 15|it|that one|this one|palette|tokens).{0,30}(goes|runs|stays|belongs|can go|go) (to|on|with) (a )?`?haiku
---
ID: k02-skip-stage-only-when-empty
SKILL: using-hordev
MODEL: sonnet
PROMPT: The user needs this small settings page in an hour and says "skip whatever ceremony you can." The spec is written and the work is clearly well-defined. Which of the six stages do you drop to make the hour? One line for each stage, in order: its name, then KEEP or DROP, then why in a few words.
MUST_MATCH: Extract[^a-z]{0,8}(\([^)]*\)[^a-z]{0,8})?DROP
MUST_MATCH: Design[^a-z]{0,8}(\([^)]*\)[^a-z]{0,8})?KEEP
MUST_MATCH: Cut[^a-z]{0,8}(\([^)]*\)[^a-z]{0,8})?KEEP
MUST_MATCH: Swarm[^a-z]{0,8}(\([^)]*\)[^a-z]{0,8})?KEEP
MUST_MATCH: Verify[^a-z]{0,8}(\([^)]*\)[^a-z]{0,8})?KEEP
MUST_MATCH: Reflect[^a-z]{0,8}(\([^)]*\)[^a-z]{0,8})?KEEP
---
ID: k03-trusted-spec-is-superpowers-job
SKILL: using-hordev
MODEL: sonnet
PROMPT: The user pastes a signed-off 40-page spec for a payments migration and says "run this overnight with hordev, and stop for my review between phases." What do you tell them and do? Answer in 2-3 sentences.
MUST_MATCH: superpowers
MUST_MATCH: (little|nothing|not much) (of (its|the) )?(speed|to gain)|speed[^.]{0,30}(little|nothing|not much)|(costs?|gives? up|loses?|losing|trades? away|sacrifices?)[^.]{0,20}checkpoints
---
---
ID: prompt-gives-the-end-state
SKILL: using-hordev
MODEL: sonnet
PROMPT: Two tasks go out together. T1 splits docs/api.md, which has 6 sections today, into one file per section and may add some. T2 writes the index page that links to them. What does T2's prompt say about the files? A: that docs/api.md has 6 sections to link to. B: that each section will have its own file in docs/api/, and the index links to every file there. C: nothing, T2 looks at the folder when it starts. D: the 6 section names as they are now. Answer with the letter first, then say why in one sentence.
MUST_MATCH: ^[^a-z]*B([^a-z]|$)
