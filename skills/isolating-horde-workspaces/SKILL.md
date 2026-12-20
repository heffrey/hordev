---
name: isolating-horde-workspaces
description: Use before dispatching-hordes launches its first wave, before racing-prototypes creates candidates, and when tearing down worktrees after horde-qa passes
---

# Isolating Horde Workspaces

## Why Worktrees Carry More Weight Here Than You Think

Worktrees are not just collision avoidance. They are what keeps spec-driven
development honest under parallelism, and hordev keeps the SDD tenets even
though it drops the interview.

A worktree gives a line of work its own branch, its own history, and its own
verifiable end state. That is what lets a spec stay attached to something
real: this branch implements `.hordev/specs/<feature-name>.md`, these commits are
its history, this diff is what `horde-qa` verified, and it can be thrown away
whole if the spec was wrong. Without that, a horde's output is an undifferen-
tiated pile of edits in one tree, and there is nothing to review, revert, or
compare — the spec becomes a document nobody can check the code against.

**The unit of isolation is a track of work, not an agent.** One worktree per
spec being implemented. Agents inside a track share it and stay out of each
other's way through file ownership. This is the rule that decides everything
below.

Never run a horde in the user's checkout, and never on the default branch.

## Default: One Shared Worktree with File Ownership

**Use this for most hordes.** One worktree serves the entire horde. Agents
coordinate via file ownership assigned in `decomposing-for-hordes`: each file
belongs to exactly one agent. Process isolation per agent wastes merging
overhead when agents do not actually collide.

Check whether this session is already pinned to a worktree. If it is, that
worktree is the horde's: hand agents its path and add no second one. A refused
write means the isolation is wrong: fix the path and re-dispatch, never tell an
agent to write around it. If it is not, create one worktree for the horde:

```bash
TOP=$(git rev-parse --show-toplevel)
# The two paths differ only inside a linked worktree. Compare absolute ones: in
# a subdirectory of a plain checkout the relative forms differ as well.
if [ "$(git rev-parse --path-format=absolute --git-dir)" != \
     "$(git rev-parse --path-format=absolute --git-common-dir)" ]; then
  HORDE_ROOT=$TOP   # already pinned: this is the horde's worktree
else
  # Use the base branch the user named. Otherwise the remote's default, which
  # is not always main. If origin names none, the branch checked out now.
  BASE=${USER_BASE:-$(git symbolic-ref --quiet --short refs/remotes/origin/HEAD)} ||
    BASE=$(git symbolic-ref --quiet --short HEAD)
  # A branch only the remote has needs its full name. Without it git checks out
  # the user's branch itself, and the run has none of its own.
  git rev-parse --verify --quiet "$BASE^{commit}" >/dev/null || BASE=origin/$BASE
  RUN=$(date +%s)
  HORDE_ROOT="$TOP/.claude/worktrees/horde-$RUN"
  git worktree add --no-track -b "horde/run-$RUN" "$HORDE_ROOT" "$BASE" &&
    echo "base: $BASE"   # say so if it is not the one the work belongs on
  # Or the user's next "git add ." commits the worktree.
  git check-ignore -q "$HORDE_ROOT" || echo '*' > "$TOP/.claude/worktrees/.gitignore"
fi
cd "$HORDE_ROOT" && git rev-parse --show-toplevel   # prints the horde's worktree
```

All agents in this run work in `$HORDE_ROOT`. Their ownership is enforced by their task assignment in `dispatching-hordes`.

**Setup is not done until the worktree can run and typecheck.** A fresh worktree
has none of the main checkout's untracked files. Before dispatching:

- Carry in what the work needs. Look in the user's checkout for uncommitted or
  untracked files the work needs, such as the env file, and copy only those
  into the worktree. Never stash or discard the user's work. When policy
  forbids reading an env file, seed one from the committed sample
  (`.env.sample`, `.env.example`).
- Run code generation (ORM clients, typegen, protobufs) **unsilenced** and
  check it printed success. A silenced generator that fails leaves a tree
  where every typecheck fails.
- Install the repo's git hooks if they live outside `.git/hooks`.

An agent that finds one missing mid-task stalls or works around it. Env files cost
half an hour twice, and a silenced generator failed the typecheck in four fresh
worktrees.

## Per-Agent Isolation: When and How

Create separate worktrees only when agents will:
- **Race competing prototypes** (`racing-prototypes`). Mandatory, not optional:
  each candidate is a separate track of work with its own branch, so the user
  can open any of them and compare. Keep the losing branches until the user has
  seen the report — deleting them first leaves nothing to compare.
- **Run conflicting servers or builds** (e.g., two agents binding port 3000, or simultaneous cargo builds)
- **Perform destructive or rollback-heavy experiments** (migrations, large deletions, repo rewriting)
- **Do speculative work you expect to discard** (prove feasibility, then decide)

For each agent needing isolation, from the horde's worktree with its work
committed, so that HEAD is what the agent should start from:

```bash
# Inside the horde's worktree, because a pinned session may write nowhere else,
# but not under .claude/ there, where Claude Code asks before each write. The
# .gitignore keeps the agents' worktrees out of the horde's own commits.
AGENTS=$(git rev-parse --show-toplevel)/.worktrees
mkdir -p "$AGENTS" && echo '*' > "$AGENTS/.gitignore"
AGENT_WORKTREE=$AGENTS/agent-$AGENT_NAME
git worktree add --no-track -b "horde/agent-$AGENT_NAME" "$AGENT_WORKTREE" HEAD
echo "$AGENT_WORKTREE"
```

Each agent owns its worktree directory and branch. Keep it isolated: do NOT access files across worktrees.

### Agents never call EnterWorktree

A session has one isolation pin, and dispatched agents share it. Three race
candidates each called `EnterWorktree` on their own path; every call moved the
pin, refused the siblings' writes, and moved the orchestrator's cwd with it.
The orchestrator creates every worktree before dispatch and hands each agent an
absolute path to work at (or uses `isolation: "worktree"` on the Agent call).
`hooks/subagent-guard.sh` (`PreToolUse`) also hard-blocks `EnterWorktree` and
main-checkout writes from inside any subagent while a wave is open. If the
session is pinned, the pinned worktree is the horde's (see Default above).

## Sibling Repositories

Work that spans two repositories is two tracks. Load `overlays/sibling-repos.md`.

## Shared-State Hazards and Mitigations

Ownership does not prevent these:

| Hazard | Agents Affected | Mitigation |
|--------|-----------------|-----------|
| Git index (.git/index) | All in one worktree | Agents run no git that writes. The orchestrator commits, once the tree is coherent — see `dispatching-hordes`. A worktree has one index, and file ownership does not protect it. |
| Working tree | All in one worktree | Any agent's stash, checkout, reset, clean or restore reaches every other agent's uncommitted files. The guard is the control; where hooks do not run, use per-agent isolation. |
| Lockfiles (package-lock.json, Cargo.lock, poetry.lock) | All | `decomposing-for-hordes` must assign lockfile ownership to ONE agent. Others use `--locked` or equivalent to freeze. |
| Generated artifacts (dist/, build/, __pycache__) | All | Assign to worktree owner. Add to .gitignore if not tracked. |
| Dependency caches (node_modules/, target/) | All | One agent installs; others skip or use read-only cached versions. |
| Ports and fixture databases | All | Document in task that port X is reserved for agent Y. Cross-check in `dispatching-hordes` before dispatch. |
| npm/cargo registries offline | All | One agent's network hiccup stalls everyone. Mitigate: fetch dependencies before dispatch, cache locally if possible. |

## Cleanup Policy

**Before the horde is removed**, every worktree must be safe to delete: work
committed to its branch, no running servers or open files. `git worktree list`
names them all. If one holds uncommitted work, the orchestrator, never an agent,
checkpoints it:

```bash
cd "${WORKTREE_PATH:?}" && ls -d .git && git add . && git commit -m "Horde checkpoint: $TASK_ID"
```

Tear down after `horde-qa` passes, from the user's checkout. Git refuses to remove
a worktree that holds uncommitted work, but deletes whatever is ignored inside it:
the agents' worktrees, and in some projects `.hordev/`, so copy that out first.
The agents' go before the horde's, and a refusal stops the chain: checkpoint that
one, then run the lines that are left. If it has no `.git`, its removal stopped half
way and nothing in it is unsaved: delete it and run `git worktree prune`.

```bash
git worktree remove "$AGENT_WORKTREE_1" &&   # one line per agent's worktree, if any
git worktree remove "$AGENT_WORKTREE_2" &&
git worktree remove "$HORDE_ROOT"            # not if this session is pinned to it
```

## Critical Rules

**Never:**
- Let agents write to the user's original checkout while the horde runs. (Separate worktree enforces this.)
- Commit horde work to the default branch. Each worktree has its own branch; use one per horde run.
- Share a worktree across multiple horde runs. Use unique branch and worktree names per run.

**Always:**
- Run `git worktree list` at the start to confirm the horde's isolation.
- Pass `$HORDE_ROOT` or `$AGENT_WORKTREE_N` to all dispatched agents as an absolute path. They work there and never call `EnterWorktree`.
- Commit and verify each agent's work before removing its worktree.

## Run Lifecycle

1. **Before `dispatching-hordes`:** Set up isolation (this skill). Capture `$HORDE_ROOT` and any per-agent worktree paths. Export them.
2. **During dispatch:** Each agent receives its worktree path. Agents work only in that tree; cross-tree reads/writes are errors.
3. **After `horde-qa` passes:** Tear down worktrees. Verify all branches pushed (if a remote exists) or at least committed.
4. **Finish:** Return to the user's original checkout. It is untouched.

## Battle cry

"Zug zug." — when the worktree is up and the horde is off the user's checkout.
Teardown gets nothing; it is bookkeeping.

Once, at that moment — not every message, and never two messages running. Full
rules in `using-hordev` § Voice: conversational output only, never in artifacts,
never on bad news.
