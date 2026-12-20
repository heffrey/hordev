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
  bullet that gives a path is an error, because it may be a surface that slipped
  out of the block. The next heading, or a later line that ends in a colon,
  starts a list of something else.
- `*` stays inside a directory, `**` crosses directories, a trailing `/`
  means everything below it.
- Write each path as it is on disk. Quotes, `<placeholders>`, `~/`, `$VAR/`,
  `{a,b}`, a line number, a link, a `!` in front, a trailing `.` or `:`, a number
  instead of a bullet, a path on the `OUTPUT` line itself and a bullet under a
  bullet are all errors.
- A task that writes nothing has no `OUTPUT`. Leave its prompt out of the wave;
  the stop gate does not judge an agent whose prompt lists no file.

## What the gate does

- `check` validates and changes nothing; `open` validates, then writes the
  marker; `close` removes it and exits 0 even if no wave was open.
- Problems print one per line as `<prompt>:<line>: <reason>`. Exit 0 is clean,
  1 is problems (nothing written), 2 is usage.
- When they pass, `check` and `open` print what each prompt may write, and each
  path that a later list in the prompt names. Read it before you dispatch. A file
  the agent must write that shows up under `not` belongs in the block:

  ```
  wave open: 2 prompts, 3 surfaces
    w.md may write src/widget.ts, admin/**
      not test/widget.test.ts (line 8): named outside OUTPUT
    b.md may write src/b.ts
  ```
- The marker records the session. Opening on an open wave replaces its list.
