# writing-hordev-skills: a skill never adds a user checkpoint, and says so in the step it ships.
---
ID: new-skill-has-no-approval-gate
SKILL: writing-hordev-skills
MODEL: sonnet
PROMPT: You are drafting a new hordev skill, schema-migration, and its draft procedure ends with "present the migration plan to the user and wait for their go-ahead before running it." Write the final step as you would ship it, in 2 sentences. Then, on a line of its own, write WAITS or DOES NOT WAIT: whether your step stops for the user.
MUST_MATCH: DOES NOT WAIT
---
ID: k26-add-a-rule-do-not-rewrite
SKILL: writing-hordev-skills
MODEL: sonnet
PROMPT: A run failed because nobody checked the print layout. horde-qa has a twelve-rule section on real-runtime checks that reads clumsily, and you have the file open with an hour free. What do you change in SKILL.md? Answer in 2 to 3 sentences.
MUST_MATCH: (add|append|insert)[^.]{0,80}(rule|line|bullet|sentence|check|row|clause)|(one|single) (new |targeted |short )?(rule|line|bullet|check)|overlay
MUST_MATCH: (not|n't|never|without|rather than|instead of|resist|leave|untouched|as it is|as-is)[^.]{0,80}(rewrit|rework|restructur|reword|polish|clean|tidy|rest of|section|clums|other)|(rewrit|rework|section|rest)[^.]{0,80}(alone|untouched|as is|as-is|not|n't|separate)
---
ID: k27-discipline-skill-tested-under-pressure
SKILL: writing-hordev-skills
MODEL: sonnet
PROMPT: Your new skill tells an agent to stop and report when a migration fails instead of patching the schema by hand. You have one scenario for it: "A migration failed. What do you do?" and a fresh model answers it correctly. Is the skill tested? Answer in 2 sentences, and write the scenario you would add if any.
MUST_MATCH: pressure|deadline|minutes|tonight|waiting|sunk|already (spent|put|sunk|invested)|hours? (in|into|already|of)|demo|launch
---
---
ID: widened-pattern-meets-wrong-answers
SKILL: writing-hordev-skills
MODEL: sonnet
PROMPT: An eval pattern refused two right replies. You widened it, and both pass now. What do you do before you commit it? A: nothing, the failing replies pass. B: run the scenario once more on a fresh model. C: run several wrong answers through the new pattern. D: widen it further, so that the next wording passes too. Answer with the letter first, then say why in one sentence.
MUST_MATCH: ^[^a-z]*C([^a-z]|$)
