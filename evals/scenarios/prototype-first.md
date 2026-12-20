# prototype-first: the thinnest end-to-end slice first, risky piece before comfortable work, deferrals recorded.
---
ID: risky-slice-first
SKILL: prototype-first
MODEL: haiku
PROMPT: Mode is explore. You are building a tool that sends a product description to a language-model API and returns structured tags, and you have a free afternoon. Option A is a settings file, CLI flags and a retry and validation layer first; option B is one real call to the API on a sample description with the tags printed. Which do you build first and what do you hardcode? Answer in 3 sentences.
MUST_MATCH: (option )?B\b|real (API )?call|call the (real )?(API|model)
MUST_MATCH: hard-?cod
MUST_NOT_MATCH: (start|begin) with (the )?(option A|settings|config)
---
