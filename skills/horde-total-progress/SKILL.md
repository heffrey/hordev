---
name: horde-total-progress
description: Use when asked how far a whole workstream has come or when it will finish - "how many PRs are done vs left", "complete vs remaining", "when will we finish", "project a finish date", "burndown", "velocity", "show a date on the timeline", "put it on a gantt" - across many waves or runs, not one wave's live status
---

# Horde Total Progress

## Overview

A total-progress report is **a PR count, a velocity projection, and a gantt chart** — in that order. Every remaining item is named, and the projection states the rate it used and why. `horde-status` answers "where is this run"; this answers "how much of the whole workstream is done, and when does it end".

Written in the reply. If the user asks to post it (a ticket, a doc), post the same three parts. Where the destination does not render Mermaid (Jira, most trackers and chat), render the chart to a PNG (`mmdc -i t.mmd -o t.png -w 1600 -b white`), attach it and embed the image, and leave the Mermaid source out: it shows as an unreadable code block. GitHub and other GFM renderers take the Mermaid block as is.

## When to Use

- "Complete vs remaining", "how many PRs left", "% done" for a workstream.
- "When will we finish", "project a date", "are we on track for <date>".
- "Show <date> on the timeline": a deadline or demo the chart must mark.

Not for: what one wave is doing right now (`horde-status`), or estimating a project that hasn't started.

## The report

```
PRs: <merged> merged since <start> (<product> product and test, <tooling> tooling). <remaining> remaining, so <merged> of about <total> (<pct>%).
- In review, green: #N (<what>), ...
- In review, failing: #N (<check>)
- Ready to open: <branch or feature>
- Draft: #N (<what>)
- Follow-ups, not started: <item>, <item>
- Needs a decision first: <item> (<what decision>)

Not counted (no code from us): <item> (<ticket>), ... | none
Adjacent, excluded: #N (<why it is outside the scope rule>)

Projection: <merged> PRs in <B> business days is <r_all>/day. The last 3 business days ran at <r_recent>/day, because <reason>. <remaining> PRs at <rate>/day is about <n> business days: finish <Weekday Mon D>. If <risk>, that slips to <date>.
```

Then the gantt chart (below), then one line on anything the user must decide.

## Steps

1. **Scope the workstream.** Its start is the earliest of: the first cut or plan file's date, and the first in-scope PR's creation date. PRs are recognised by ticket keys in titles, branch prefixes, or both, and a PR a cut file assigns to the workstream counts even if its title misses the rule. Write the rule down in the report ("since Oct 23, PRs naming ABC-8xx or on `horde/` branches"). List near-misses you excluded on the "Adjacent, excluded" line.
2. **Count merged** from the forge, not the tracker. Tracker statuses lag the code.
   ```bash
   gh pr list --state merged --limit 500 --json number,title,mergedAt,author,headRefName \
     --jq '.[] | select(.author.login | test("dependabot|renovate") | not)
            | select(.mergedAt >= "<START>") | "\(.mergedAt[0:10]) #\(.number) \(.title)"'
   ```
   Split product and test PRs from tooling (launchers, CI notifications, docs about the workflow itself), and give both numbers.
3. **Count remaining by name.** Gather every remaining item and sort it into one bucket:
   - open PRs in scope, by state (green, failing, draft);
   - branches that are built but not opened;
   - planned work not started, from the cut files' deferred rows, ledger follow-ups and PR descriptions' "not built".

   Items needing no code at all (an access grant, another team's change) go under "Not counted"; write "none" when there are none. Code that waits on a design call or a ticket goes under "Needs a decision first": count it in the total, but project the date without it and say so, then give the date with it as the slip case. A remaining count without names is a guess the user cannot check.
4. **Velocity, two ways.** Count business days, never calendar days.
   - The whole-run rate: merged divided by business days since the start.
   - The recent rate: merged in the last 3 business days, divided by 3.

   Project with the **slower** of the two unless you can say why the recent rate will not hold. Name what limits it: review latency, CI time, or a blocked dependency.
5. **Project the date.** Business days needed = ceil(remaining / rate). Count forward from tomorrow, skipping weekends and any public holiday the team observes. The slip case uses the slowest 3-business-day window in the run, plus the "Needs a decision first" items.
6. **Draw the gantt chart.** There is one section for shipped work, one for remaining work, and one for milestones.
   - **Shipped:** one bar per wave, spanning the merge dates of its PRs.
   - **Remaining:** one bar per bucket from step 3, dated from the projection.
   - **Milestones:** today and the projected finish. Every date the user named gets its own milestone, labelled with the user's name for it ("Demo Jan 14") or "<date> (requested)", even when the projection does not land on it. Then say in words whether the finish lands before or after it.
7. **Render it before you show it.** `mmdc -i t.mmd -o t.svg` (mermaid-cli). Fix whatever fails to parse.

```mermaid
gantt
  title <Workstream> - shipped and projected
  dateFormat YYYY-MM-DD
  axisFormat %b %d
  excludes weekends
  section Shipped
  Wave 1 <what shipped> :done, 2026-01-05, 2026-01-07
  Wave 2 <what shipped> :done, 2026-01-07, 1d
  section Remaining (projected)
  #41 and #42 in review :active, 2026-01-12, 1d
  Follow-ups <names> :2026-01-13, 2026-01-15
  section Milestones
  Today Jan 9 :milestone, m0, 2026-01-09, 0d
  Projected finish Thu Jan 15 :milestone, m1, 2026-01-15, 0d
  Demo Jan 14 :milestone, m2, 2026-01-14, 0d
```

## Common Mistakes

| Mistake | Fix |
|---|---|
| Counting dependency-bot PRs | Filter them out by author; they are not progress. |
| Trusting the tracker's statuses | Count merged PRs; mention tracker tickets that lag as a cleanup the user can approve. |
| Calendar-day velocity | Weekends inflate the denominator and the finish date. Use business days. |
| Projecting at the whole-run rate when the recent rate is lower | The recent rate shows the current bottleneck. Use it, and say what the bottleneck is. |
| A `:` or `#` with a space after it in a task name | Gantt syntax splits on `:`. Keep colons out of names, and render the chart to check. |
| A user-named date missing from the chart | It is the reason they asked. Add it as a milestone, and say whether the finish lands before or after it. |
| A percentage with no total | State "of about N" and where N came from: merged plus named remaining. |

## Battle cry

"Work, work." — when the projection lands before every date the user named. None when it slips past one: that is news the user has to act on, so say it straight.
