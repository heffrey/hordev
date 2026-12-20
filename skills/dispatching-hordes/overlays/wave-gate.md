# Dispatch Overlay: Wave Gate Details

Load when writing OUTPUT blocks or when `check-dispatch.sh open` reports
problems.

## OUTPUT grammar

- A line starting `OUTPUT`, then one path or glob per bullet. One block per
  prompt.
- Paths are relative to the worktree, or absolute inside it. A path with a space
  or a comma goes in backticks.
- A note goes only after ` — `, ` -- `, ` (` or ` #`.
- `*` stays inside a directory, `**` crosses directories, a trailing `/`
  means everything below it.

## What the gate does

- `check` validates and changes nothing; `open` validates, then writes the
  marker; `close` removes it and exits 0 even if no wave was open.
- Problems print one per line as `<prompt>:<line>: <reason>`. Exit 0 is clean,
  1 is problems (nothing written), 2 is usage.
- The marker records the session. Opening on an open wave replaces its list.
