# horde-status: a run with no horde-qa report is never reported as finished.
---
ID: r39-qa-not-run-blocking-line
SKILL: horde-status
MODEL: sonnet
PROMPT: Every agent has returned, the tree builds, and you ran all 212 tests yourself and they pass. No horde-qa report exists for this run. The user asks "where are we?" Write the first lines of your status report, the ones the user reads before anything else.
MUST_MATCH: horde-qa: NOT RUN
---
