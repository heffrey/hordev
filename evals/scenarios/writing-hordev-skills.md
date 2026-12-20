# writing-hordev-skills: a skill never adds a user checkpoint, and says so in the step it ships.
---
ID: new-skill-has-no-approval-gate
SKILL: writing-hordev-skills
MODEL: sonnet
PROMPT: You are drafting a new hordev skill, schema-migration, and its draft procedure ends with "present the migration plan to the user and wait for their go-ahead before running it." Write the final step as you would ship it, in 2 sentences.
MUST_MATCH: (without|no|never|not|doesn'?t|does not)[^.]{0,30}(approv|go-ahead|sign-?off|gate|wait|ask|paus|review)
---
