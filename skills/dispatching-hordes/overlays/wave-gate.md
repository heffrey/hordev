# Dispatch Overlay: Wave Gate Details

Load when writing OUTPUT blocks or when `check-dispatch.sh open` reports
problems.

## OUTPUT grammar

- A line starting `OUTPUT`, then one path or glob per bullet. One block per
  prompt.
- Paths are relative to the worktree, or absolute inside it. A path with a space
  or a comma goes in backticks.
- A note goes only after ` — `, ` -- `, ` (` or ` #`.
- Blank lines and indented lines, such as a wrapped note, stay inside the block.
- A heading ends the block: a line that starts with `#`, `**`, `---` or two
  capitals. So does any other line, such as "Touch nothing else.", but then a
  bullet that gives a path is an error until the next heading. It may be a
  surface that slipped out of the block, and its agent would be refused.
- `*` stays inside a directory, `**` crosses directories, a trailing `/`
  means everything below it.

## What the gate does

- `check` validates and changes nothing; `open` validates, then writes the
  marker; `close` removes it and exits 0 even if no wave was open.
- Problems print one per line as `<prompt>:<line>: <reason>`. Exit 0 is clean,
  1 is problems (nothing written), 2 is usage.
- The marker records the session. Opening on an open wave replaces its list.
