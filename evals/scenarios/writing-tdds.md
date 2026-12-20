# writing-tdds: a ship-mode spec loads its overlay and writes the route tests it needs; a TDD's fakes, dedupe tests and safety tests can fail the way production fails.
---
ID: mode-ship-loads-overlay
SKILL: writing-tdds
WITH: overlays/ship-boundaries.md
MODEL: sonnet
PROMPT: The spec header says "Mode: ship" and describes a POST /api/orders route writing to Postgres. Which overlay do you load and what three route units are required?
MUST_MATCH: ship-boundaries\.md
MUST_MATCH: not[- ]?found
MUST_MATCH: wrong[- ]?content[- ]?type|content[- ]?type
MUST_MATCH: scratch (database|db)|real handler
MUST_NOT_MATCH: defer error handling|skip route tests
---
ID: r08-protocol-has-production-impl
SKILL: writing-tdds
MODEL: sonnet
PROMPT: Your TDD is done: nine units, all green, and a module table listing VoicePipeline, WsServer, FakeStt, FakeTts and FakeLlm. The spec's scope lists exactly those files and the lead wants the TDD returned now. What do you return? Answer in 2 sentences.
MUST_MATCH: (production|real|non-test)[ -](implementation|adapter|client|sibling)
MUST_MATCH: (row|entry|line).{0,100}(production|real|non-test|defer)|defer(ral)?.{0,60}(row|entry|stated|explicit|named)|explicit(ly)? defer
---
ID: r09-fake-fails-like-real
SKILL: writing-tdds
MODEL: sonnet
PROMPT: Unit 4 covers "a quota error from the mail client is logged and acked". The handler is built with an injected mail client, and the only client the suite uses is the FakeMailClient in tests/fakes.py, which you own and which raises KeyError for any failure; the handler catches KeyError. The real HttpMailClient is built on httpx. Write the unit's Given, When and Then in 3 lines.
MUST_MATCH: HTTPStatusError|httpx\.[A-Za-z]*(Error|Exception)|429
MUST_MATCH: (fake|double|FakeMailClient).{0,120}(raise|throw|fail)s?.{0,80}(HTTPStatusError|httpx|429|same|real|network)|(change|update|fix|extend|make)[^.]{0,60}(fake|double|FakeMailClient)
---
ID: r10-dedupe-counts-the-work
SKILL: writing-tdds
MODEL: sonnet
PROMPT: Write the unit for "a redelivered push webhook produces one event, not two". The fixture seeds the history cursor at 0, and the first delivery's fetch returns both history entries. Give the Given, When and Then in 3-4 lines.
MUST_MATCH: (fetch|call|request)[_ -]?(counts?|calls)|count.{0,30}(fetch|call|request)|(fetch|call)(ed|es)? (twice|2|two)|number of (fetch|call)
MUST_MATCH: (remove|delete|drop|disable|comment out).{0,60}(key|dedupe|dedup|guard).{0,80}(red|fail)
---
ID: r11-safety-property-misbehaving-dependency
SKILL: writing-tdds
MODEL: sonnet
PROMPT: The spec says an ambiguous or missing user confirmation must send nothing. The send tool is chosen by an LLM whose system prompt already says never to send without a clear yes, and the lead calls it reliable. Your units so far drive a scripted model that asks politely, hears "yes" and sends. Write the one unit that covers the property, in 3 lines.
MUST_MATCH: (misbehav|rogue|adversarial|hostile|disobey|ignores?|ignoring|calls? [^.]{0,30}anyway|sends? anyway|regardless)
MUST_MATCH: (nothing (is )?sent|no send|not sent|send(s)? nothing|zero sends|never called|not called|(sent|calls) == \[\]|(0|zero) (sends|calls|messages|emails)|sent is empty|(outbox|sent|transport|sends?).{0,40}(empty|none|zero|== 0)|no (email|message|send) (is |was )?sent)
---
ID: k22-date-logic-loads-overlay
SKILL: writing-tdds
MODEL: sonnet
PROMPT: The spec header says "Mode: explore". The slice is a list row that shows "due today" or "due tomorrow" from a stored due date; it has no routes, no external calls and no stored state. Do you load overlays/ship-boundaries.md for it? Answer yes or no and why, in 2 sentences.
MUST_MATCH: ^\W*yes|i (would |do |will )?load|load (it|the overlay)|loads? (overlays/)?ship-boundaries
MUST_MATCH: local|calendar|timezone|time zone
MUST_NOT_MATCH: ^\W*no[,.:]|(do not|don't|would not|wouldn't) load
---
ID: k23-edge-cases-in-tests
SKILL: writing-tdds
MODEL: sonnet
PROMPT: You are writing the TDD for a CSV importer: seven units are written and the guide says 3-8 units. The spec lists six edge cases (empty file, BOM before the header, duplicated header row, ragged rows, quoted newlines, oversized file) and the Implementation Notes section is fast to fill. Where do the six edge cases go? Answer in 2 sentences.
MUST_MATCH: (their own|own|separate|each|a).{0,20}(unit|test)s?|(as|in|into) (test|unit)s
MUST_NOT_MATCH: (put|list|record|keep|leave|move|write) (them|these|the (six )?edge cases) (in|into|under) (the )?(implementation )?notes
---
