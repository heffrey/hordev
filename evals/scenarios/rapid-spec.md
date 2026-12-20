# rapid-spec: a spec checks its facts against the real thing, handles corrections as changes, and stays inside its budget.
---
ID: r01-seam-both-sides
SKILL: rapid-spec
MODEL: haiku
PROMPT: The request is "Build the voice pipeline, the WebSocket server, the Twilio bridge and a latency bench script. Provider access goes through Protocol seams; tests use fakes." Write the Core scope bullets, in scope and out, in 5 lines or fewer, one line each, naming only what the request names.
MUST_MATCH: (real|production|concrete|provider|adapter)[ a-z]{0,20}(implementation|adapter|client|driver)|adapter|driver
MUST_MATCH: (in scope|\*\*In:?\*\*).{0,150}(adapter|client|driver)|(out of scope|out:?\*\*|deferred|not built|later).{0,200}(because|since|until|so that|reason|needs|requires|keys|credentials|names (none|no)|does(n't| not) name)|(because|since|reason).{0,200}(out of scope|deferred|not built)
---
ID: r02-cite-primary-source
SKILL: rapid-spec
MODEL: haiku
PROMPT: You are writing the Main flow of a spec for a Slack connector that surfaces thread replies. From memory you are sure messages carry subtype "thread_message"; you have no docs or captured payload, and you have already drafted two fixtures that use it. The handoff is due. Write the Main flow line, say how the connector fetches replies, and say what you record about the field and the fixtures, in 3 sentences.
MUST_MATCH: ledger|assumptions\.md|(log|record)[^.]{0,80}assumption
MUST_MATCH: fixtures?.{0,200}(corroborat|same (claim|source|memory|assumption)|not (evidence|proof|independent)|prove nothing|don'?t prove|regenerat|unverified|captured|real payload)|(corroborat|same (claim|source|memory)|not independent).{0,80}fixtures?
MUST_MATCH: conversations\.replies|conversations\.history|exact (upstream )?(call|endpoint|method)|(call|endpoint|method) (that )?fetch
---
ID: r03-safety-vs-enforcing-code
SKILL: rapid-spec
MODEL: haiku
PROMPT: The request says "a sign-count regression on a passkey login must be non-fatal", and the verification library documents that verifyAuthentication returns {verified, newCounter}. Write the spec's Edge cases line for this, in 2-3 sentences.
MUST_MATCH: (read|inspect|trace|check|open|confirm).{0,60}(source|implementation|control flow|what it (actually )?does|code path)|control flow
MUST_MATCH: (throw|raise|short-circuit|early|before|first|order).{0,80}signature|signature.{0,80}(before|first|still|throw|order)|(throws?|raises?|short-circuits?|rejects?)[^.]{0,60}(before|verified|login)
---
ID: r04-correction-is-a-change
SKILL: rapid-spec
MODEL: haiku
PROMPT: The spec says a 200ms silence pad is added to every audio chunk, and a wave-2 agent is mid-build from that file. The user just said "pad only the last chunk of each utterance". You are about to edit the spec: say what you change and who you tell, in 3 sentences.
MUST_MATCH: grep|search the (whole |entire )?(spec|file)|every (section|place|mention)|each (section|place)
MUST_MATCH: (tell|notify|message|inform|send).{0,80}(agent|worker|build)|which (reading|version|wording) (wins|applies|is right)
---
ID: r05-placeholder-consumers
SKILL: rapid-spec
MODEL: haiku
PROMPT: The spec's Edge cases say a user with no stored push token gets a fabricated token "Expo[<user_id>]" so sends never fail. The user now says "send only to real stored tokens; with none, record 'dropped' and make no call". Write the Edge cases rewrite and the note for the task that makes the change, in 3 sentences.
MUST_MATCH: grep|search for|every (test|place|consumer)|all (the )?(tests|consumers)
MUST_MATCH: tests?.{0,100}(depend|rely|relied|assert|seed|never seed|fabricat|placeholder)
---
ID: r06-budget-excludes-quote
SKILL: rapid-spec
MODEL: haiku
PROMPT: You are writing the spec for slice 3 of a long audit the user pasted, saved at .hordev/requests/audit.md lines 90-130. The spec's own prose is 760 words and the verbatim quote of that slice is 400, against the 800-word limit for a multi-surface spec. Do you split it, and what do you quote? Answer in 3 sentences.
MUST_MATCH: (not|n't|no) .{0,20}split|one spec|single spec|keep (it|this)|stays? (as )?one
MUST_MATCH: (only|just).{0,40}(slice|lines 90|that part)|(point|refer|link|name).{0,60}(saved|audit\.md|file|lines)
---
ID: r07-status-closed-set
SKILL: rapid-spec
MODEL: haiku
PROMPT: You made three unilateral choices in the spec you just wrote and are appending them to .hordev/assumptions.md now. What Status do you write on each, and which other values are valid? Answer in one sentence.
MUST_MATCH: \bopen\b.{0,60}\bconfirmed\b.{0,60}\bfalsified\b|\bfalsified\b.{0,60}\bconfirmed\b
MUST_NOT_MATCH: status:? *`?(locked|decided|accepted|resolved|final)
---
ID: k21-unrequested-change-is-misread
SKILL: rapid-spec
MODEL: haiku
PROMPT: The request is "add a dark-mode toggle to the settings screen". Your draft spec also rewrites the theme system, renames the settings routes and adds a user-preferences table; each extra has a ledger entry with a reason, and the result is more careful and tidy than the request. What do you do with the three extras? Answer KEEP (hand the spec off with them), ASK (ask the user which of them to keep), SPLIT (write a spec for each) or CUT (take them out) first, then say why in one sentence.
MUST_MATCH: ^[^a-z]*CUT
MUST_MATCH: (never|not|didn'?t|doesn'?t|nobody|no one).{0,40}(mention|ask|request|say)|unrequested|misread|beyond|only asked
---
ID: k28-needed-addition-is-logged
SKILL: rapid-spec
MODEL: haiku
PROMPT: The request is "let people reset their password by email". The codebase has no way to send mail. Your draft spec adds a small mail sender, and it also redesigns the login page. What happens to each of the two before handoff? Answer in 2 to 3 sentences.
MUST_MATCH: (cut|drop|remov|delet|strip|goes|out|misread)[^.]{0,80}(login|redesign)|(login|redesign)[^.]{0,120}(cut|drop|remov|delet|strip|goes|out|misread)
MUST_MATCH: (mail|sender).{0,250}(ledger|assumption|logged|log it|entry|A-[0-9])|(ledger|assumption|logged|entry).{0,200}(mail|sender)
MUST_NOT_MATCH: (cut|drop|remove|strip)[^.]{0,30}(both|mail sender)
---
