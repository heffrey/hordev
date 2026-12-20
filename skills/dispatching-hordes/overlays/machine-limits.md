# Dispatch Overlay: Machine Headroom & Command Bounds

Load before wide waves (10+ agents), shared-machine runs with local services
(DB stacks, dev servers, workers), or runs with network/shell hooks.

## Check the machine before a wide wave

The horde does not run alone. Ten-plus agents, a local database stack (~1.8GB),
and three dev servers exhausted memory and the OS killed every server, twice.
If a wave will not fit, stop unused services or split the wave.

- **Size from measured headroom, not a fixed count.** Immediately before launch,
  measure CPU idle and reclaimable memory against one agent's peak (install,
  dev server, test run, commit hook) plus a reserve for the user's apps, and
  check free disk. Re-measure ~90 seconds after launch before trusting the next
  reading: installs and hooks lag.
- **Do not use the load average.** On macOS it counts I/O-blocked and
  endpoint-agent threads and read 25–60 while CPU was 60% idle.
- **Keep commit hooks narrow.** Six agents whose commit hooks each ran the full
  suite drove load past 500 and timed out unrelated tests; run fewer concurrent
  hooks and scope hooks to tests a change reaches.
- **Reclaim disk immediately.** Remove a worktree as soon as its branch merges;
  worktrees and build caches fill disks fast.
- **A deliberate mitigation is state, not a to-do.** When you stop a service or
  shrink a wave to fit, record it in `.hordev/assumptions.md` with the reason
  and what makes it safe to undo, so later steps do not restart it and re-trigger
  OOM kills. Read that entry before undoing anything that looks like an
  unfinished job.

## Bound every command that can block

A blocked command stalls the whole run silently (a stray `cat` waiting on stdin
cost 50 minutes; an unbounded `git push` cost 17 minutes):

- Network calls (`git push`, `fetch`, `gh`, `curl`) get a 60-second bound:
  `timeout 60` where installed (stock macOS has none; Homebrew coreutils
  installs `gtimeout`), or the tool's own limit (`curl --max-time 60`).
- Commands that might read stdin get `< /dev/null`.
- Background commands get a check at a stated time, not "when it finishes".
- A call with no output after twice its normal duration is stuck: kill it and
  retry once with a bound. Kill it by process id. A `pkill -f` pattern matches
  every command line on the machine that holds the words, such as a session whose
  prompt names the same file.
- In zsh, brace variables before a colon (`${b}:`); `$b:r` and `$b:t` act as
  history modifiers and silently mangle refspecs like `$b:refs/...`.
