# Assumptions: hordev 1.0.0

Decisions made without asking while building 1.0.0. Prefix `HV`.

## HV-001: The hooks act only while a wave is open

Decided: `.hordev/dispatch/.active` names the session and the prompts of the wave that is out. Without it, or in another session, both subagent hooks stay silent.
Rationale: Saved prompts outlive their run, and some projects commit `.hordev/`, so "a dispatch folder exists" left the guard on long after the run ended.
Rejected: Enforcing whenever `.hordev/dispatch/*.md` exists, as 0.9.0 did.
Blast radius: Large — an orchestrator that forgets to open the wave gets no enforcement at all.
Falsified by: A run log entry where agents ran git or wrote outside OUTPUT with no wave open.
Checked: QA, 2026-12-20: 53 payloads with no wave open drew no reply, and a live wave was enforced.
Status: confirmed
---

## HV-002: One path per OUTPUT bullet, checked before dispatch

Decided: The wave gate rejects a prompt whose OUTPUT bullets are not one path or glob each. A note may follow the path after a dash, in parentheses, or after ` #`.
Rationale: Two real runs' prompts had 155 bullets a parser could not read and 17 it could, so enforcing without a gate denies agents their own files.
Rejected: A looser parser that guesses which words in a bullet are paths.
Blast radius: Medium — the grammar is a frozen interface from 1.0.
Falsified by: Orchestrators repeatedly failing the gate on prompts a reader would call clear.
Status: open
---

## HV-003: The guard is a guardrail, not a sandbox

Decided: It reads Bash commands for git that writes, and checks the editing tools against OUTPUT. It does not catch files written through Bash, git that another program runs (a script, make, `gh pr checkout`), git held in a variable, text piped into a shell, an alias, or an agent writing a sibling's file (HV-004).
Rationale: The failures on record are agents running git directly and editing files they did not own; a full shell parser in awk costs more than it catches.
Rejected: Denying Bash redirection, or parsing every construct.
Blast radius: Medium — one missed write surfaces at reconcile, in `git status`.
Falsified by: A logged collision that came in through one of the named gaps.
Checked: second QA pass, 2026-12-20: the gap list was incomplete, and grouped options (`sudo -Hu root`), heredoc bodies and `$((...))` got past it. Both are corrected. `tests/fixtures/guard-denied.tsv` is the list of what it refuses. Third pass: a heredoc given to a shell is a gap too, `time { … }` got past it, and seven dry runs were refused. The last two are corrected. Fourth pass: five of 8,592 commands from real sessions give a shell a heredoc with git in it. All five work in scratch folders, so it stays a named gap. Four more read-only forms were refused (`git lfs prune -d`, `git lfs migrate info`, `git mergetool --tool-help`, `git commit -Sm --dry-run`), and are corrected.
Status: open
---

## HV-004: OUTPUT is enforced as the union of the wave

Decided: An agent may write any file some prompt in the open wave owns. The gate refuses a wave in which two prompts own one file.
Rationale: A hook payload names an agent by an id the orchestrator never sees before dispatch, so a hook cannot tell which prompt is whose.
Rejected: Matching an agent to its prompt by reading its transcript on every tool call.
Blast radius: Small — an agent can still write a sibling's file, and reconcile compares each report with the diff.
Falsified by: A logged collision between two agents of one wave with the guard on.
Status: open
---

## HV-005: Agents may run git fetch

Decided: The guard allows `git fetch` along with the other read-only forms.
Rationale: It moves remote-tracking refs and touches neither the index nor the working tree, and checks against the default branch need it.
Rejected: Denying it, as 0.9.0 did.
Blast radius: Small — a sibling comparing against origin sees it move mid-wave.
Falsified by: An agent's result that changed because another agent fetched.
Status: open
---

## HV-006: A shared worktree stays the default

Decided: One worktree per track of work, with the guard and a checkpoint commit per wave protecting it. Per-agent isolation is for the cases the skill already lists, and for harnesses where the hooks do not run.
Rationale: The amendment that asked for per-agent isolation did so because "nobody runs git" was only a request; the guard makes it a control, and merging a branch per agent costs every wave.
Rejected: `isolation: "worktree"` for every concurrent wave.
Blast radius: Medium — a stray git command the guard misses can still lose one wave of work.
Falsified by: A wave lost to a git command with the guard on.
Status: open
---

## HV-015: What the OUTPUT block may have lost is an error, and what was read is printed

Decided: Blank and indented lines stay inside the block. A heading ends it. Any other line ends it too, and from there to the next heading a bullet that gives a path is refused at the gate, as are a numbered path, a path with no bullet, a bullet under a bullet, and a path in a form no file has (quotes, `<placeholder>`, `~/`, `$VAR/`, `{a,b}`). What cannot be told from prose is printed instead: `check` and `open` list what each prompt may write and each path a later list names.
Rationale: A blank line used to end the block and drop what followed. The gate then missed an overlap, and the guard refused an agent the file its prompt gave it.
Rejected: Adding each layout that QA names to the refusals, which the second pass showed never ends; taking such a bullet as a surface, which would let a "Read first:" list widen what agents may write; ignoring it, as before.
Blast radius: Medium — 1.0 freezes the grammar, so it starts strict: accepting more later breaks no prompt.
Falsified by: Orchestrators who keep rewriting prompts the gate refused for a list that was never a write surface.
Checked: second QA pass, 2026-12-20: a bullet under a label such as `**Tests**` was still dropped without a word. The printed list is the answer to that. On 374 real and fresh prompts the stricter grammar accepts the same ones as before.
Status: open
---

## HV-016: The stop gate sends back a worker that edited nothing and reports nothing

Decided: When the last message holds no word for work, the agent's own transcript decides. If it shows one of the wave's prompts (`WORKTREE:` or `.hordev/dispatch/`) and no Write, Edit, MultiEdit or NotebookEdit call, the agent goes back once.
Rationale: On 62 plan-like replies written by two models, the phrase list caught 10; with this it catches 57. It sends back none of 55 finished reports and none of the 78 past workers on this machine that finished.
Rejected: A longer phrase list, since plans rarely use stock phrases; a model as judge, which costs a call at every stop; the transcript alone, since an agent may write through Bash.
Blast radius: Small — a wrong block costs one turn, because the next stop always goes through.
Falsified by: A finished worker sent back, or a change in the transcript's format, which `evals/live-hooks.sh` would show.
Checked: second QA pass, 2026-12-20: five of five agents that were asked only to read were sent back, and one answer was lost, because only the last message reaches the orchestrator. Replaced by HV-017.
Status: falsified
---

## HV-017: The stop gate judges only an agent whose prompt lists files

Decided: The gate reads the agent's own prompt from its transcript, through the same grammar as the wave gate. A prompt that lists files under OUTPUT makes it a worker: a last message with no word for work and no Write, Edit, MultiEdit or NotebookEdit call goes back once, as HV-016 decided. A prompt that lists none makes it a reader, and nothing is checked. With no readable prompt only the stock phrases and the stub markers count. Every message asks for the whole report again.
Rationale: A reader's answer is the work, and it has no edit to show. On 159 plan-like replies from three models the gate catches 143. It sends back none of 152 finished reports with an edit, 1 of 36 that worked through Bash, 3 of 36 that had nothing to change, and none of 36 readers. Live, four readers were left alone and three workers repeated their whole report.
Rejected: A list of agent types to exempt, since readers are dispatched as `general-purpose` too; dropping the transcript check, which takes the catch from 57 to 10 of 62.
Blast radius: Small — a worker sent back for nothing loses one turn.
Falsified by: A reader sent back, or a worker whose prompt lists files and whose finished report was lost.
Checked: third QA pass, 2026-12-20: the figures above come from plans written to a bare request. Of 32 plans by agents that had a prompt in hordev's own form, 3 went back: such a plan repeats the prompt's BLOCKED, NEEDS FROM ORCHESTRATOR and "files changed". Who is a worker stands; how a worker is judged is replaced by HV-019.
Status: falsified
---

## HV-019: The stop gate goes by what a worker did before what it says

Decided: The transcript puts a worker in one of three groups. One that edited a file is sent back only for a stock plan phrase with no word for work. One that ran nothing but commands that read (a closed list: `ls`, `grep`, `sed` without `-i`, any `git`) is sent back unless it says nothing needed changing. After any other command, its words decide as in HV-016. In every group a worker that states it is BLOCKED, or a need, may stop; mentioning the words is not stating it.
Rationale: A plan quotes its prompt, so the words of finished work and of a block are in it. What the agent ran is not a matter of wording.
Rejected: A longer list of plan phrases; a model as judge, which costs a call at every stop.
Blast radius: Small — a wrong block costs one turn, because the next stop always goes through.
Falsified by: A worker that edited a file and finished is sent back, or a worker that only read gets a plan through without stating a block or a need.
Checked: live, 2026-12-20: in auto mode an agent reports through a tool call and the hook runs inside it. A block there refuses the report, the agent works on, and its second report arrives. The same in interactive sessions, for plain agents and for named ones. Fourth QA pass: commands that write were classed as reading (`find -exec rm`, `yq -i`, `sort -o`, awk that prints to a file), and are corrected. The list will miss others; the worker is then sent back once and says what it did.
Status: open
---

## HV-020: A message that names a saved prompt hands it over, unless it reads like a review

Decided: The stop gate takes an agent whose message names a saved prompt for the worker that owns its files, unless the message says it is a review: it opens with "check" or "compare", says "change no file", or says not to carry the prompt out.
Rationale: The other way round does not hold. A rule made from 36 ways to hand a prompt over knew all 117 real ones, and 26 of 42 that models then wrote for other situations. The ways to ask for a review are few. On a new set the first version of this rule knew 46 of 47 hand-overs and 32 of 48 reviews. As it stands it knows all 238 hand-overs of the three sets and 121 of 141 reviews.
Rejected: Judging every agent that names a saved prompt, which sends every reviewer back; a marker in the prompt, which an orchestrator can forget.
Blast radius: Small — a review it misses is sent back once. Live, four of four such reviewers repeated their findings and changed no file. A worker it takes for a reviewer is not judged, as in 0.8.5.
Falsified by: A hand-over taken for a review in a real run, or a reviewer that starts to edit after it is sent back.
Status: open
---

## HV-018: A per-agent worktree sits in `.worktrees/` inside the horde's

Decided: `<horde worktree>/.worktrees/agent-<name>`, with a `.gitignore` holding `*` beside it. The teardown removes the agents' worktrees before the horde's.
Rationale: Tested live in four places. A pinned session may write nowhere outside its worktree. Under `.claude/` inside it, an unpinned session is refused as a sensitive file. Only a folder inside the horde's worktree and outside `.claude/` works in both.
Rejected: `.claude/worktrees/agent-<name>` beside the horde's, which a pinned session cannot write; the same path inside it, which the skill had and an unpinned session cannot write.
Blast radius: Medium — every race runs in these folders.
Falsified by: A candidate refused a write in its own worktree, or an agent's worktree committed into the horde's branch.
Status: open
---

## HV-007: HORDEV_GUARD has one value, off

Decided: `HORDEV_GUARD=off` disables both subagent hooks. 0.9.0's `on`, which forced the guard outside hordev projects, is dropped.
Rationale: With a wave marker there is nothing for `on` to force, and variables freeze at 1.0.
Rejected: Keeping `on` as an undocumented alias.
Blast radius: Tiny — 0.9.0 was never released.
Falsified by: Someone needing enforcement with no wave open.
Status: open
---

## HV-008: SKILL.md is capped at 200 lines and 1,600 words

Decided: The test suite fails a SKILL.md past either. Overlays carry the rest.
Rationale: 200 lines alone is met by writing long lines; the longest skill after #15's compression is 1,563 words.
Rejected: A line cap only.
Blast radius: Small — the number can move in a later release.
Falsified by: A needed rule that only fits by cutting another rule still in use.
Status: open
---

## HV-009: A run's working files stay out of git

Decided: `.gitignore` in this repository keeps `.hordev/` local except the run log and this ledger.
Rationale: Dispatch prompts carry absolute paths and this repository is public.
Rejected: Committing specs and TDDs as durable artifacts.
Blast radius: Tiny — affects only this repository.
Falsified by: A later run needing this run's spec or TDD and not having it.
Status: open
---

## HV-010: Two proposed rules are held back

Decided: "Answer a flagged decision with the assertions that would fail" and "check 'never appears anywhere' against existing tests" do not ship in 1.0.0.
Rationale: The first is marked untried in the proposal; the second rests on one entry, and the forced-edit grep covers its cause.
Rejected: Shipping every proposal in the file.
Blast radius: Small — both stay in the proposals file for the next cycle.
Falsified by: Another run logging either failure.
Status: open
---

## HV-011: This run is built under the 0.8.5 hooks

Decided: The 1.0 hooks run live only during Verify, in scratch repositories.
Rationale: A session's hooks are fixed when it starts, and this one started with the installed 0.8.5 plugin.
Rejected: Restarting the session mid-run to load them.
Blast radius: Medium — enforcement during a real multi-agent wave stays unproven until the next run.
Falsified by: The first 1.0 run logging a wrong denial or a missed one.
Checked: QA, 2026-12-20: one real wave of three agents ran under the 1.0 hooks in a headless session, and `evals/live-hooks.sh` passes.
Status: confirmed
---

## HV-012: The stop gate lets a report through only when it asks for something

Decided: `BLOCKED` or `NEEDS FROM ORCHESTRATOR` exempts a report when something is asked. "Nothing is BLOCKED" and "NEEDS FROM ORCHESTRATOR: none" do not.
Rationale: the prompt skeleton makes every agent write that heading. Of 130 real reports, 18 had it and 12 of those said "none", so the first design skipped the stub check for exactly the agents that followed the skeleton.
Rejected: dropping the exemption, because a blocked agent has nothing left to fix and a second block would only loop it.
Blast radius: Small — an agent is blocked at most once, and the reason says how to answer.
Falsified by: a blocked agent stopped by the gate because it phrased its request in a way the pattern reads as "none".
Status: open
---

## HV-013: check-ids.sh exits 2 on a file it could not read, and the wave gate stays shut

Decided: a file `awk` gave up on is an error, not a clean file.
Rationale: on macOS the check called a ledger clean after reading half of one artifact. Exit codes are promised from 1.0, so the code has to be right before then.
Rejected: exit 1, which means an ID is missing and would send someone looking for it.
Blast radius: Tiny — callers that test for zero see no difference.
Falsified by: a run held up by a file that has nothing to do with it.
Status: open
---

## HV-014: The Stop hook counts failures only when something it counts has changed

Decided: `reflect.sh` keeps a checksum of the index, the limits, the `dormant` marker and every readable indexed log in `~/.claude/hordev/counted`, and recounts only when it differs. `counted` is a cache, not one of the promised files.
Rationale: The hook runs after every turn in every project. Counting 25 logs took 0.9 s a turn, and 1.0's git call per log made it slower.
Rejected: Comparing modification times (a copied or restored log keeps an old one); counting only in projects that have a `.hordev/` (the marker would then be out of date when the next run starts).
Blast radius: Small. Deleting the file costs one count.
Falsified by: A class that started recurring again in an indexed log while the hook stayed dormant, with the log's text changed since the last count.
Status: open
---

## HV-300: A change to a section 11 promise is major; additive changes are minor

Decided: Adding a run-log class, a new script or a new env var is a minor release. Renaming or removing a section 11 item, or changing what it means, is a major release.
Rationale: 1.0 is the first promise to installed users; a rename that reaches them through the marketplace breaks them without warning.
Rejected: Treating every interface change as major, which would put a major version on every class addition.
Blast radius: Medium — the rule sets what a marketplace install can be updated across.
Falsified by: A minor release that breaks a promised item in a live install.
Status: open
---

## HV-301: The README Status line drops "Early"; version.sh's README pattern changes with it

Decided: The Status line reads "Stable. Version X.Y.Z." The README site in `scripts/version.sh` SITES changes in the same commit. The site is not dropped.
Rationale: The pattern `^Early\. Version` fails loudly on the first bump once the wording changes, and the Status section must stop saying Early.
Rejected: Keeping "Early" so `version.sh` is not touched, which contradicts the slice.
Blast radius: Tiny — one pattern in one script.
Falsified by: `scripts/version.sh` failing after the release commit.
Status: open
---

## HV-179: Git is consulted only when the project is a repository top level

Decided: reflect.sh runs `git worktree list` only when `git -C "$ROOT" rev-parse --show-toplevel` equals `$ROOT` physically. A project that is a subdirectory of a repository behaves as 0.9.0.
Rationale: A project directory under an unrelated enclosing repository (a dotfiles repo in the home directory, a temp directory inside a checkout) would otherwise adopt that repository's worktree logs.
Rejected: Always asking git; resolving the subdirectory against each listed worktree.
Blast radius: Small — a monorepo session started in a subdirectory does not see out-of-tree worktree logs, as today.
Falsified by: A user starting sessions in a monorepo subdirectory and missing logs in out-of-tree worktrees.
Status: open
---

## HV-180: A project is the physical git common directory of a log's worktree

Decided: `recent_tally` counts projects by the physical `git rev-parse --git-common-dir` of the log's worktree, when git is present and the worktree is its own top level; otherwise the old sed rule applies.
Rationale: Contract section 7 asks for it; the same top-level guard as HV-179 keeps plain directories inside an enclosing repository on the old rule, so the existing dormancy fixtures are unchanged.
Rejected: Counting by repository top level of the main worktree.
Blast radius: Medium — it decides when reflection goes dormant.
Falsified by: A convergence that fires with fewer real repositories than HORDEV_CONVERGE_PROJECTS, or fails to fire with enough.
Checked: QA, 2026-12-20, for worktrees. A second clone of one repository still counts as a second project.
Status: confirmed
---

## HV-182: The validator diagnoses a log with no EVENT line and at least one problem

Decided: the diagnosis prints as `<file>: ` plus the text in the TDD, replaces the per-line output, and applies when no line begins `EVENT:` and today's rules report a problem. Empty and title-only logs stay `ok, 0 entries`.
Rationale: Contract section 7 says "content but no EVENT: line" and "exit status unchanged"; a title and plain text exit 0 today and an existing test asserts it. The contract does not say whether the line carries a file prefix; with several logs per call it must.
Rejected: Diagnosing every no-EVENT log with any non-blank text; printing the bare text with no file prefix.
Blast radius: Small — reflect.sh reads only the exit status.
Falsified by: A caller that matches the line without the file prefix, or a log of plain text the maintainer wants flagged.
Status: open
---

## HV-151: The wave gate fails closed on a broken install and is lenient on close

Decided: Usage errors exit 2 with stderr beginning `usage: check-dispatch.sh`. `check` and `open` exit 2 with a message on stderr when `hooks/lib.sh` or `skills/assumption-ledger/check-ids.sh` is missing beside the script's physical directory, or when the worktree directory does not exist. A prompt file that does not exist is a problem (`<name>:0: no such prompt file`, exit 1). `close` exits 0 for any worktree, existing or not.
Rationale: The hooks stay silent when they cannot work, but the gate is the step a person runs and reads; a gate that passes without checking opens a wave it never validated.
Rejected: Exit 0 silently on a missing sibling, as the hooks do.
Blast radius: Small — only a broken install is affected.
Falsified by: A teardown that runs `close` after the worktree is gone and needs a nonzero exit to notice.
Status: open
---

## HV-152: Ownership overlap is found between a literal path and a glob, and between identical patterns

Decided: Two prompts conflict when a literal path (no `*` or `?`) of one is covered by a pattern of the other, or when both hold the same pattern text. Two different globs that overlap, such as `src/*.ts` and `src/a.*`, are not compared. A prompt listing one path twice does not conflict with itself.
Rationale: Deciding glob-against-glob overlap in awk is the parser the spec refused to write (HV-003); the failures on record were the same file named twice or under a directory glob.
Rejected: Expanding globs against the file system; a general glob intersection.
Blast radius: Small — two overlapping globs are caught at reconcile by comparing each report with the diff.
Falsified by: A logged collision between two waves' globs the gate passed.
Status: open
---

## HV-154: The guard exempts nothing inside a wave's worktree, `.hordev/` included

Decided: Contract §5 step 6 is read literally. A target inside the wave's worktree is allowed only when `wave_surfaces` covers it, so `.hordev/run-log.md` is denied unless some prompt lists it. A target in the main checkout or another worktree of the project is denied, wherever the worktrees are kept; the guard reads `.git` to find them. Any other target is allowed, so `HORDEV_HOME` and `/tmp` need no special case and the guard no longer reads `HORDEV_HOME`.
Rationale: 0.9.0's blanket `.hordev/` allowance let an agent edit another agent's prompt or the ledger; the Design and Reflect agents list the `.hordev/` files they write, or run with the wave closed.
Rejected: Keeping the `.hordev/` and `HORDEV_HOME` allowances.
Blast radius: Medium — an agent whose prompt forgets to list a `.hordev/` file is refused and reports it.
Falsified by: A run log entry where a worker was denied a `.hordev/` file it was told to write.
Checked: QA, 2026-12-20: a write under `.hordev/` inside the worktree was refused unless a prompt listed it.
Status: confirmed
---

## HV-155: Guard command reading rules the contract leaves open

Decided: `git clean` is allowed with `--dry-run` or a group of short options holding `n`, although `clean` is otherwise always denied. For `config`, `--get…`, `--list` and `-l` count in any argument position; `get` and `list` count as the first argument. After a wrapper word (`sudo env command time nohup nice exec timeout gtimeout xargs`) the reader skips tokens starting `-`, `NAME=value` tokens, bare durations such as `60`, `5s` or `2m`, and the one token after each value option: sudo `-u -g`, env `-u`, nice `-n`, timeout and gtimeout `-s -k`, xargs `-I -n -P -L -s -d -E -a`. The next token is the command word. After `eval`, the remaining words are read as a command line. A command word with a path is read by its last component. Corrected after QA: the long forms of those options are listed too, and for a shell the reader goes through its options (`-o`, `-O`, `--rcfile` take a value) to the first word that is not one, which is the command when `-c` was among them.
Rationale: The contract names the wrappers and "their options" without saying which options take a value, and lists `clean` twice.
Rejected: Treating every token after a wrapper as an option until a `git` token appears.
Blast radius: Small — a wrapper option outside the list can hide git, which HV-003 already names as a gap.
Falsified by: A denial of a command that does not run git, or a write that came through a wrapper option outside the list.
Status: open
---

## HV-157: The stop gate calls a message a plan when a plan phrase matches and nothing in it reports work

Decided: The gate blocks when the message has a plan or approval phrase ("here is the … plan", "shall I proceed", "would you like me to", "awaiting your approval", a heading line "… plan", "let me know if") and no report of work. A work word counts only when it is not negated, not still to come, and not about the plan itself, so "I've created a detailed plan" is a plan. The exact patterns are in the script. Corrected after QA: "let me know if" counts only beside a word about going ahead, because it closes many finished reports, and the phrases are no longer the only test (HV-016).
Rationale: 0.9.0's phrase list alone blocked a finished report that said "the plan in the prompt" or ended "Would you like me to also add a README section?"; each such block costs the worker a turn.
Rejected: Phrase match alone; judging by the message's first or last line.
Blast radius: Medium — a plan that claims work it did not do passes; the stub scan and `horde-qa` still catch missing code.
Falsified by: A logged plan that passed the gate, or a finished report that was blocked.
Checked: QA, 2026-12-20: four finished reports that closed with "let me know if" were sent back, and 52 of 62 plan-like replies went through. HV-016 adds the transcript, and the phrases were narrowed.
Status: falsified
---

## HV-158: The stop gate's stub scan covers every owned file the message names, and QA and Reflect rely on a closed wave

Decided: A token in the message names a file when it resolves, against the wave's worktree or as an absolute path inside it, to a readable regular file that `wave_surfaces` covers. Any extension counts. A stub marker is one of `NotImplementedError`, `FIXME`, `TODO:` then `implement`, `fill` or `finish`, `#` or `//` then `stub` not followed by a letter, `throw new Error(` with `not implemented`, `TODO implement` without the colon, `todo!(`, `unimplemented!(`, and `panic(` or `fatalError(` with `not implemented`, `unimplemented` or `TODO`. The reason lists up to three `file:line` per file, relative to the worktree. 0.9.0's exemptions for `Result: PASS|FAIL`, `proposed-amendments.md`, `nothing repeated` and `no amendment` are dropped; `horde-qa` and Reflect run after the wave is closed, and step 4 silences them. Since HV-017 an agent whose prompt lists no file is not scanned either.
Rationale: Contract §6 lists seven steps and none of those exemptions; a false positive costs one more stop, because `stop_hook_active` then silences the gate.
Rejected: Skipping `.md` files and `.hordev/`; keeping the report-text exemptions.
Blast radius: Medium — an orchestrator that dispatches QA before closing the wave gets one extra block per marker named.
Falsified by: A QA or Reflect report blocked while the wave was still open.
Checked: second QA pass, 2026-12-20: a reviewer that quoted a marker was blocked while a wave was open. HV-017 exempts it when its transcript can be read.
Status: falsified
---

## HV-250: A rapid-spec build that adds what the request never mentions is a misread, not a ledger entry

Decided: In rapid-spec's Reading check, an element the request never mentions is cut. The current clause "every added element gets a ledger entry with a reason or is removed" is replaced; a ledger entry is kept only for an addition the request cannot be built without.
Rationale: K21 restores "such a build is a misread too, reread the request", and a clause that lets a logged extra pass contradicts it.
Rejected: Keeping both sentences, which leaves a spec that adds a table and a rewrite "with a reason" passing the check.
Blast radius: Small — one bullet in one skill; a spec that needs an enabling addition still logs it.
Falsified by: A run where a needed addition was cut under this rule and horde-qa Question 0 failed the build for it.
Status: open
---

## HV-286: horde-status prints the falsified large-blast-radius line first and `horde-qa: NOT RUN` second

Decided: Both are blocking lines above the run header. When both apply, the falsified assumption of Large or Existential blast radius comes first, then `horde-qa: NOT RUN`.
Rationale: The skill already says a falsified large assumption goes before anything else; R39 adds a second blocking line and the contract does not order the two.
Rejected: Putting NOT RUN first, which would bury a falsified existential assumption that sends the run back to rapid-spec.
Blast radius: Tiny — the order of two lines in one report.
Falsified by: A status report with both conditions where the user acted on the wrong one first.
Status: open
---

## HV-287: "The QA plan" is the list of ledger IDs in the horde-qa dispatch prompt

Decided: R40's "QA plan" means the entries named in the prompt that dispatches the fresh verifier. An entry that hands work to QA is copied there by ID by the orchestrator.
Rationale: Contract section 10 uses the term without defining it, and the dispatch prompt is the one place the verifier is guaranteed to read.
Rejected: A separate QA plan file, which adds an artifact no hook or test reads.
Blast radius: Small — a one-sentence definition in one skill; no new path.
Falsified by: A horde-qa report that did not attack an entry whose status handed it to QA, with the ID absent from the dispatch prompt.
Status: open
---
