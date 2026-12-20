# QA Overlay: PR Merge Gating (`ship` mode)

Load when the user has approved merging PRs from a hordev run or batch.

## Gate each merge on a fresh check in the same step

Never reuse an earlier check reading. Immediately before every merge, confirm
all four hold:

- CI is green with nothing still running.
- No review thread is unresolved, from humans or bots.
- No human PR-level comment or review summary is newer than the author's last
  reply (inline threads are not the whole conversation).
- Bot reviewers have re-run since the last push; they post new findings after
  each push.

## Sequential landing & tracker updates

- Wait for the default branch's CI to pass after each merge before starting the
  next: two PRs each green alone can break main together.
- Update issue trackers only after the forge confirms the PR merged, inside a
  conditional — never as the next command in a sequence that continues on
  failure.
