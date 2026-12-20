# hordev run log

Append-only. Format defined by `improving-hordev`. CLASS was added in 0.7.0 and
back-filled into the entries below; nothing else in them changed.

---

EVENT: Bootstrap run. 12 haiku agents dispatched in one message to write the
initial skill library, cannibalizing superpowers skills as source material.
All 12 produced usable files; none returned a plan instead of content.
SKILL: dispatching-hordes
COST: one-off
CLASS: other
RULE:
---

EVENT: Agents committed their own work to the shared git index without being
asked. 4 of 12 committed, 8 did not, producing an inconsistent history and
concurrent writes to one index. Nothing was lost, but only by luck.
SKILL: dispatching-hordes
COST: one-off
CLASS: agent-git
RULE: The horde agent prompt contract must state who commits. Default: agents
write files only, the orchestrator commits.
---

EVENT: rapid-spec and writing-tdds each invented a different location for the
spec artifact ("the file path you determine" vs unspecified), and rapid-spec
invented a one-line assumption format that contradicted the fuller entry
format defined by assumption-ledger. Caught in QA at the seam.
SKILL: decomposing-for-hordes
COST: one-off
CLASS: format-drift
RULE: Shared artifact paths and file formats are interfaces. The orchestrator
fixes them before dispatch and inlines them in every agent prompt.
---

EVENT: writing-tdds came back at 262 lines against a stated 80-150 line bar,
with a section title duplicated at top level. Re-dispatched with specific
defects; returned at 194 lines, still over budget but coherent.
SKILL: dispatching-hordes
COST: one-off
CLASS: budget-overrun
RULE:
---

EVENT: Two skill descriptions came back as summaries rather than trigger
conditions (improving-hordev scoped to a single file state, rapid-spec
describing its own capabilities). Both would have failed to fire in situations
they are meant for.
SKILL: writing-hordev-skills
COST: one-off
CLASS: format-drift
RULE:
---

EVENT: The skill forbidding machine-specific paths in a public repo contained a
machine-specific path in its own example.
SKILL: writing-hordev-skills
COST: one-off
CLASS: other
RULE:
---

EVENT: isolating-horde-workspaces told agents to stage and commit their own
work, contradicting the rule just added to dispatching-hordes. Second
appearance of the same commit-ownership defect, so it clears the repeat bar.
Both skills now say agents do not run git and the orchestrator commits.
SKILL: decomposing-for-hordes
COST: systemic (2 times)
CLASS: duplicate-rule
RULE: When two skills describe the same shared resource, one of them owns the
rule and the other links to it. Never state it twice.
---

EVENT: Worktree isolation was framed only as collision avoidance. It is also
what keeps a spec attached to a reviewable, revertible branch, which is the
SDD tenet hordev keeps. The unit of isolation is a track of work, not an agent.
SKILL: isolating-horde-workspaces
COST: one-off
CLASS: other
RULE:
---

EVENT: Hook end-to-end execution could not be verified in the authoring
session; the sandbox refused to run the scripts. Verified by syntax check and
by validating the JSON payload shape separately. Still unproven in a live
session.
SKILL: horde-qa
COST: one-off
CLASS: green-but-broken
RULE:
---

EVENT: Declined from an improvement brief built on two runs: moving QA to
sonnet. It was chosen by hand once in a product run. With no approval gate on
specs or TDDs, verification is the only check on the design, so QA stays on
opus; sonnet was added for bounded judgment on existing code instead.
SKILL: using-hordev
COST: one-off
CLASS: other
RULE:
---

EVENT: Agent-written run logs in three projects since 0.7.0 all failed
validate-run-log.sh: entries without CLASS or separators, and one log in an
invented WHAT/CAUSE/FIX format that the validator passed as 0 entries. The
skills that write the log never show its format. None could be tallied across
runs. Found while reading them by hand for 0.8.0.
SKILL: improving-hordev
COST: systemic (3 times)
CLASS: format-drift
RULE: reflect.sh validates each grown log and asks for a rewrite before
Reflect; the validator flags invented fields before the first separator.
---

EVENT: The reflect hook asked for reflection twice in one session on entries
already reflected on: once for worktree copies of a log, once after a
fast-forward rewrote the main checkout's copy. It read a newer file as a grown
log, and the same copies were indexed as separate runs by the tally.
SKILL: improving-hordev
COST: systemic (2 times)
CLASS: other
RULE: Growth is an entry not asked about before, keyed on EVENT text; a copy of
a log is not a run.
---

EVENT: Twice in one run a prompt stated as fact something another task in the
same wave was changing. The docs spec was told to describe the evals as they
are while a worker was splitting them into one file per skill. The worker doing
the splitting was told to assert "6 scenarios" while four others were about to
add more. Both were caught in review, before anything was built on them.
SKILL: dispatching-hordes
COST: systemic (2 times)
CLASS: dispatch-gap
RULE: When tasks run at the same time, a prompt states the end state they all
share, and never a count or a layout that a sibling is changing.
---

EVENT: The stop gate passed its 184 checks and took up to 13.7 s on an ordinary
report. It started one process for every word of the message. The design set a
time limit for the guard and none for the stop gate. Found by feeding it 130
real agent reports.
SKILL: writing-tdds
COST: one-off
CLASS: green-but-broken
RULE: Every hook gets a time limit unit, on input the size real sessions send.
---

EVENT: The stop gate was specified to exempt any report that holds the words
NEEDS FROM ORCHESTRATOR. The prompt skeleton makes agents write that heading,
and 12 of the 18 real reports that hold it say "none", so the stub check was off
for all of them. The design and its tests agreed with the spec. Real reports
were on disk the whole time.
SKILL: rapid-spec
COST: one-off
CLASS: unchecked-fact
RULE: A rule about text that agents write is checked against text agents wrote.
---

EVENT: The isolating skill's setup block printed the two paths that show whether
a session is already in a worktree, then created a second worktree either way.
The paths it printed also differ in any subdirectory of a plain checkout. Its
scenarios passed, because they ask a model what it would do and never run the
block.
SKILL: horde-qa
COST: one-off
CLASS: green-but-broken
RULE: A command block in a skill is run once in every case its text names.
---

EVENT: 10 of 79 eval scenarios failed on replies that were right. Each pattern
was written from one or two replies, and the same answer came back in other
words. Three workers reworded a skill to satisfy a pattern before anyone had
read the failing reply.
SKILL: writing-hordev-skills
COST: systemic (10 times)
CLASS: tdd-defect
RULE: Run a new scenario six times and read every failing reply before changing
the skill or the pattern.
---

EVENT: Three workers reported that the anchor check cannot see a phrase that
wraps across two lines, and broke lines in five skills to suit it. The check
collapses whitespace. Their wording had differed from the anchor. Wrapping one
anchor in a scratch copy settled it.
SKILL: horde-qa
COST: systemic (3 times)
CLASS: unchecked-fact
RULE:
---

EVENT: Two designers shared one scratch directory, and one of them ran
rm -f out/oldB-* in it. On a case-insensitive disk that also matches the other's
oldb-* files. The prompt told each to prefix files with a task id, and the two
prefixes differed only in case.
SKILL: dispatching-hordes
COST: one-off
CLASS: write-collision
RULE: Give each agent a scratch directory of its own, not a file prefix.
---

EVENT: A worker testing the reflect hook ran it once by hand without
HORDEV_HOME, and the hook recorded two scratch projects in the user's real
index. The worker noticed and removed exactly those lines. The test file sets
the variable; the prompt said nothing about runs outside it.
SKILL: dispatching-hordes
COST: one-off
CLASS: dispatch-gap
RULE: A prompt for code that writes under the user's home names the variable
that redirects it, for every run and not only in the tests.
---

EVENT: check-ids.sh passed files it had only half read. On macOS, awk stopped at
the first line where a three-byte slice split a character, and the script took
the missing output as no findings.
SKILL: assumption-ledger
COST: one-off
CLASS: green-but-broken
RULE: A checker that calls another tool fails when that tool fails.
---

EVENT: The Stop hook recounted failures across every indexed run log after every
turn, in every project: 0.9 s a turn with 25 logs on disk, in 0.8.5. A 1.0 change
that asks git about each log made it slower, and all 83 of its tests passed.
Found by timing it against a copy of a real index.
SKILL: writing-tdds
COST: systemic (2 times)
CLASS: green-but-broken
RULE: Every hook gets a time limit unit, on input the size real sessions send.
---

EVENT: The README's stage diagram showed Design on haiku, above a table that said
sonnet. The release that moved the stage updated the table and the skills. No
test can read a bitmap.
SKILL: horde-qa
COST: one-off
CLASS: duplicate-rule
RULE: A picture that repeats a table is drawn as text a test can compare.
---

EVENT: A test took its expected counts from this repository's own run log, which
grows by design. Eight correct new entries broke it.
SKILL: writing-tdds
COST: one-off
CLASS: tdd-defect
RULE: A fixture is a copy, never a file the project keeps writing to.
---

EVENT: The worktree setup block put the horde on the user's own branch. When the
base the user names exists only on the remote, `git worktree add <path> <base> -b
<new>` ignores -b and creates a local branch named after the base, tracking the
remote one. Five of six fresh models ran the block with the bare name.
SKILL: isolating-horde-workspaces
COST: one-off
CLASS: green-but-broken
RULE: A block that takes a branch name is run once with a branch that exists only
on the remote.
---

EVENT: The wave gate opened a wave in which two prompts owned one file. A blank
line between two OUTPUT bullets ends the block, so the later bullet was dropped
and nothing said so.
SKILL: dispatching-hordes
COST: one-off
CLASS: green-but-broken
RULE: A parser that stops early reports what it did not read.
---

EVENT: The README and the changelog said a git write in `bash -c` does not get
past the guard. `bash -euo pipefail -c` does: the reader takes the value of -o for
the script. Every fixture used plain `bash -c`.
SKILL: dispatching-hordes
COST: one-off
CLASS: unchecked-fact
RULE: A public claim that something is caught is tested in the forms people type.
---

EVENT: The injected entrypoint skill can outgrow what a session accepts with every
check green. Claude Code replaces hook context over 10,000 characters with a
2,000-character preview. 0.8.5 was over the limit; 1.0 is 635 characters under it.
Padded past it, the word budget, the suite and the live check all passed.
SKILL: writing-hordev-skills
COST: one-off
CLASS: green-but-broken
RULE: The suite caps the entrypoint in characters, and the live check asks for its
last heading, not its first.
---

EVENT: The eval runner told the model the answers. `claude -p` ran inside the
repository, so each reply was written with the branch name and the last five
commit subjects in view, and those name the rules under test. Two rounds of scores
were noted as real before QA saw it.
SKILL: writing-hordev-skills
COST: one-off
CLASS: green-but-broken
RULE: A fresh-model test runs in an empty folder outside any repository.
---

EVENT: The stop gate caught 10 of 62 plan-like replies that two models wrote for
it, with all 240 of its assertions passing. One author had chosen both the phrases
it looks for and the sentences that tested them.
SKILL: writing-tdds
COST: one-off
CLASS: green-but-broken
RULE: A check that matches wording is tested on text its author did not write.
---

EVENT: The stop gate sends back an agent whose whole task was to read and answer.
Only its last message reaches the orchestrator, so five of five short answers came
back cut, and one was lost: "The answer above stands." This falsifies HV-016. The
rule had been tried on plans and on finished writers, never on a reader.
SKILL: dispatching-hordes
COST: one-off
CLASS: green-but-broken
RULE: A hook that makes an agent speak again asks for the whole report again.
---

EVENT: The fix for dropped OUTPUT bullets covered the layouts QA had named, not the
class. A bullet under a label inside the block (`**Tests**`, `NEW FILES:`) is still
dropped without a word: two prompts owned one file and the wave gate opened.
SKILL: dispatching-hordes
COST: systemic (2 times)
CLASS: green-but-broken
RULE: A gate that reads a list prints what it read.
---

EVENT: The live hook check failed in three of seven runs with the hook working every
time. Its new probe tells the agent to use no tool, and the check passes only if the
agent then writes a file, so it measures obedience.
SKILL: writing-tdds
COST: one-off
CLASS: tdd-defect
RULE: A check of a hook does not depend on a model choosing between two orders.
---

EVENT: The per-agent setup block puts each agent's worktree inside the horde's. `git
status` there never comes clean, and the skill's own checkpoint, `git add .`, commits
the nested worktrees as submodule entries. The block's test stops before that step.
SKILL: isolating-horde-workspaces
COST: one-off
CLASS: green-but-broken
RULE: Test a printed setup block together with the checkpoint and teardown beside it.
---

EVENT: The README still says `xargs`, `sudo` and `$(...)` do not get a git write past
the guard. `xargs -0n 50 git add`, `sudo -Hu root git commit` and a `git stash` inside
`$((...))` do. The fixes after the first QA pass added the forms it had listed.
SKILL: dispatching-hordes
COST: systemic (2 times)
CLASS: unchecked-fact
RULE: A public claim about a guard lists the tested forms, not the wrapper's name.
---

EVENT: The per-agent setup block put worktrees where an unpinned session may not write:
under `.claude/` inside the horde's worktree, Claude Code refuses each write as a
sensitive file. The block had been run in tests, never by an agent that then wrote.
SKILL: isolating-horde-workspaces
COST: one-off
CLASS: green-but-broken
RULE: Try a new workspace path with a real agent's write, pinned and unpinned.
---

EVENT: The printed teardown went on after Git refused to remove an agent's worktree.
Its last line then removed the horde's, with that worktree and its uncommitted work
inside it as ignored files. A mutation that swapped the lines passed the block's test.
SKILL: isolating-horde-workspaces
COST: one-off
CLASS: green-but-broken
RULE: Test a teardown with work left uncommitted in what it tears down.
---

EVENT: In a live race an agent cleared a stuck run with `pkill -f 'bin/slugify'`. The
pattern matched another session whose prompt named that file, and killed it in the
middle of its wave. `machine-limits.md` said to kill a stuck call, not how.
SKILL: dispatching-hordes
COST: one-off
CLASS: resource
RULE: Stop a stuck command by its process id, never by a name or pattern.
---

EVENT: Eval scenarios refused right answers again. Eleven patterns were widened in
three rounds, and the same scenario failed the next run in new words. Asked for KEEP
or DROP per stage instead of "which do you drop?", it passed nine runs of nine.
SKILL: writing-hordev-skills
COST: systemic (3 times)
CLASS: tdd-defect
RULE: Ask for a closed answer in an eval scenario when the rule allows one.
---

EVENT: `check-ids.sh` called a defined ID missing, about once in 100 runs on a busy
machine, and the wave gate refuses on that. It piped the ledger into `grep -q` under
pipefail: grep stops at the first match, the writer fails, and found reads as not
found. Twelve places did this. The guard's matcher did too, so a wave with a long
file list could have an agent refused its own file.
SKILL: dispatching-hordes
COST: one-off
CLASS: green-but-broken
RULE: Where pipefail is on, the last command of a pipe reads to the end.
---

EVENT: The changelog says the stop gate caught 143 of 159 plans. Those were written to a
bare request. Agents given a prompt in hordev's own form repeat its words BLOCKED and
NEEDS FROM ORCHESTRATOR in their plans, and the gate lets such a reply go: it sent back
3 of 32 real ones.
SKILL: writing-tdds
COST: systemic (2 times)
CLASS: green-but-broken
RULE: A check on what agents write is tested on replies to the prompts the skill writes.
---

EVENT: The README says the guard looks inside heredocs, and the line that named a heredoc
given to a shell as a gap is gone. `bash <<'EOF'` around `git commit` is allowed: only a
substitution in a heredoc is read. It also says dry runs pass, and `git pull --dry-run`
and six more are refused.
SKILL: dispatching-hordes
COST: systemic (3 times)
CLASS: unchecked-fact
RULE: Each form a public claim about the guard names has a line in its fixtures.
---

EVENT: The printed checkpoint runs `cd "$WORKTREE_PATH"` and then `git add .` on a line of
its own. With the variable unset, or its folder gone, it commits the user's unfinished
files to the branch they are on. The block's test always sets the variable.
SKILL: isolating-horde-workspaces
COST: systemic (2 times)
CLASS: green-but-broken
RULE: Test a printed block with its variables unset and with their folders gone.
---

EVENT: The hooks had been run live only in headless sessions with `acceptEdits`. In auto
mode an agent reports through a tool call; there a plan went through because it said "no
compiler check ran", and nothing had shown whether a refused report arrives later.
SKILL: horde-qa
COST: systemic (2 times)
CLASS: green-but-broken
RULE: Before release, run a hook live in each permission mode and kind of session.
---

EVENT: CI on macOS failed on a commit whose suite passed on Ubuntu and locally. Seven
tests measured a hook against the clock while the suite ran all its files at once, and a
busy runner took over a second for 0.2 s of work. They count CPU time now.
SKILL: writing-tdds
COST: one-off
CLASS: tdd-defect
RULE: Test a speed limit on CPU time, not on the clock.
---

EVENT: The first whole run from a plain request showed what no test of a part had. The
Stop hook asked for Reflect after Reflect had written its proposals, and the answer to
the hook took the place of the run's summary. The horde's worktree also showed up in the
user's `git status`, where `git add .` commits it as a submodule.
SKILL: horde-qa
COST: systemic (3 times)
CLASS: green-but-broken
RULE: Before release, give one plain request to a fresh session, let the whole run
finish, and read its last message.
---

EVENT: In a UTF-8 locale macOS awk and sort take many different non-ASCII names for
equal. The guard let an agent write `docs/日本人.md` when it owned `docs/日本語.md`, and
the wave gate called the two one file. No test had a non-ASCII name in it.
SKILL: dispatching-hordes
COST: one-off
CLASS: green-but-broken
RULE: A script that compares names sets LC_ALL=C, and its tests hold two names that
differ only in non-ASCII letters.
---

EVENT: The corrected checkpoint still could commit the user's staged work to their own
branch. `git worktree remove` can stop half way and leave the folder without its `.git`;
git then finds the user's checkout above it. The fix had been tested with the folder
gone, not with the folder half gone.
SKILL: isolating-horde-workspaces
COST: systemic (3 times)
CLASS: green-but-broken
RULE: A printed block that commits first checks that the folder it is in has its own
`.git`.
---

EVENT: Eval patterns were widened until every right answer passed, and 15 of 22 wrong
answers passed too. Two scenarios had rejected theirs before.
SKILL: writing-hordev-skills
COST: systemic (4 times)
CLASS: tdd-defect
RULE: Keep three wrong answers beside an eval pattern, and run them after every change
to it.
---

EVENT: The stop gate judged a reviewer as the worker whose prompt its message named. The
first fix was a list of ways to hand a prompt over. It knew all 117 real messages it was
made from, and 26 of 42 that models then wrote for other situations.
SKILL: writing-tdds
COST: systemic (2 times)
CLASS: green-but-broken
RULE: Measure a rule about wording on messages written after the rule, for situations it
was not made from.
---
