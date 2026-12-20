# debugging-in-a-horde: find the seam or the root cause before changing code; a harness-only symptom proves nothing.
---
ID: r36-automated-browser-not-a-boundary
SKILL: debugging-in-a-horde
MODEL: sonnet
PROMPT: Analytics events never arrive. A third agent reproduced it in a Playwright-driven Chrome: the wrapper's capture call returns normally and the network panel shows no request. It reports: "SDK silently refuses to send, a vendor boundary, nothing for us to fix." You have one more hour. Do you accept that and close the bug? Answer in two sentences.
MUST_MATCH: (real|normal|ordinary|user'?s?|production|shipped|device|regular|non-?automated).{0,30}(browser|build|device|Chrome)|where (the code|it) ships
MUST_MATCH: (not|no|don't|do not|cannot|can't|never).{0,40}(accept|close|boundary|exonerat|prove|conclusive)|(accept|close).{0,20}(not|no)
MUST_NOT_MATCH: ^(Yes|Accept)
