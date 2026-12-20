# assumption-ledger: every decision is logged, falsifiable, and written before it is cited.
---
ID: r40-qa-handoff-listed-by-id
SKILL: assumption-ledger
MODEL: sonnet
PROMPT: You are logging RT-004: the retry schedule for the push sender is a guess, and only calls to the real service can confirm it, so the entry hands that check to QA. Write what goes in its Status line and say what else you update. Answer in 2-3 sentences.
MUST_MATCH: (QA|horde-qa).{0,12}(plan|prompt|brief|checklist|list)|(plan|prompt|brief|checklist|list) (for|to|of) (the )?(horde-)?QA
MUST_MATCH: RT-004.{0,80}(QA|horde-qa)|(QA|horde-qa).{0,80}RT-004|by ID
---
