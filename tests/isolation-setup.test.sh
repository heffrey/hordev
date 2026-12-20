#!/usr/bin/env bash
# isolating-horde-workspaces: its shell blocks, run exactly as printed. A model copies
# them into a shell, and every bug found in them so far was in the git calls. The last
# one sat between blocks: the checkpoint committed the worktrees the setup had made.
set -uo pipefail
. "$(dirname "$0")/lib.sh"

SKILL="$REPO/skills/isolating-horde-workspaces/SKILL.md"
export GIT_AUTHOR_NAME=hordev-test GIT_AUTHOR_EMAIL=test@example.invalid
export GIT_COMMITTER_NAME=hordev-test GIT_COMMITTER_EMAIL=test@example.invalid
export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null
unset USER_BASE BASE HORDE_ROOT AGENT_WORKTREE WORKTREE_PATH AGENT_WORKTREE_1 AGENT_WORKTREE_2

D=$(cd -P "$(scratch)" && pwd -P)
block() {  # block <n>: the nth bash block of the skill, to $D/block-<n>.sh
  awk -v want="$1" '/^```bash$/ { n++; on = 1; next } /^```$/ { on = 0 } on && n == want' "$SKILL" > "$D/block-$1.sh"
}
block 1; block 2; block 3; block 4
assert_contains "the first block creates the horde's worktree" "$(cat "$D/block-1.sh")" 'HORDE_ROOT='
assert_contains "the second creates an agent's" "$(cat "$D/block-2.sh")" 'AGENT_WORKTREE='
assert_contains "the third is the checkpoint" "$(cat "$D/block-3.sh")" 'git commit'
assert_contains "the fourth is the teardown" "$(cat "$D/block-4.sh")" 'git worktree remove'

setup() {  # setup <n> <dir> [VAR=value]...: the block in its own shell; sets OUT, its last line LAST, and ST
  local n=$1 dir=$2; shift 2
  OUT=$(cd "$dir" && env "$@" bash "$D/block-$n.sh" 2>"$D/err"); ST=$?
  LAST=${OUT##*$'\n'}
}
same() { if [ "$2" = "$3" ]; then pass "$1"; else fail "$1" "expected: $3 | got: $2"; fi; }
tip() { git -C "$1" rev-parse "$2"; }
branch() { git -C "$1" symbolic-ref --short HEAD; }
upstream() { git -C "$1" rev-parse --abbrev-ref '@{upstream}' 2>/dev/null || echo none; }

# A remote whose default branch is trunk, with a branch the clone has never checked out.
git init -q -b trunk "$D/up"
git -C "$D/up" commit -q --allow-empty -m one
git -C "$D/up" checkout -q -b feature
git -C "$D/up" commit -q --allow-empty -m two
git -C "$D/up" checkout -q trunk
clone() {  # clone <name>: a fresh clone with a subdirectory and the user on their own branch
  git clone -q "$D/up" "$D/$1"
  git -C "$D/$1" checkout -q -b mine
  git -C "$D/$1" commit -q --allow-empty -m three
  mkdir -p "$D/$1/apps/web"
}

clone a
for at in . apps/web; do
  setup 1 "$D/a/$at"
  same "from $at: exit 0" "$ST" 0
  assert_contains "from $at: says what it was cut from" "$OUT" "base: origin/trunk"
  case "$LAST" in "$D/a/.claude/worktrees/horde-"*) pass "from $at: the worktree is under the repository's .claude/worktrees" ;;
    *) fail "from $at: the worktree is under the repository's .claude/worktrees" "$LAST $(cat "$D/err")" ;; esac
  case "$(branch "$LAST")" in horde/run-*) pass "from $at: on its own branch" ;; *) fail "from $at: on its own branch" "$(branch "$LAST")" ;; esac
  same "from $at: cut from the remote's default branch" "$(tip "$LAST" HEAD)" "$(tip "$D/a" origin/trunk)"
  same "from $at: tracks nothing, so a push cannot land on the base" "$(upstream "$LAST")" none
  same "from $at: the user's checkout stays on their branch" "$(branch "$D/a")" mine
  same "from $at: their git status does not show the worktree" "$(git -C "$D/a" status --porcelain)" ""
  git -C "$D/a" add . 2>/dev/null
  same "from $at: nor does their next git add take it in" "$(git -C "$D/a" ls-files -s | grep -c '^160000')" 0
  git -C "$D/a" worktree remove "$LAST"; git -C "$D/a" branch -q -D "$(git -C "$D/a" branch --list 'horde/run-*' --format='%(refname:short)')"
done

clone b
setup 1 "$D/b" USER_BASE=feature
same "a base only the remote has: exit 0" "$ST" 0
case "$(branch "$LAST")" in horde/run-*) pass "a base only the remote has: the run gets its own branch" ;;
  *) fail "a base only the remote has: the run gets its own branch" "$(branch "$LAST") $(cat "$D/err")" ;; esac
same "a base only the remote has: cut from it" "$(tip "$LAST" HEAD)" "$(tip "$D/b" origin/feature)"
same "a base only the remote has: no local branch of that name appears" "$(git -C "$D/b" branch --list feature)" ""

clone c
setup 1 "$D/c" USER_BASE=mine
same "a local base: cut from it" "$(tip "$LAST" HEAD)" "$(tip "$D/c" mine)"

printf '.claude/worktrees/\n' > "$D/c/.gitignore"; rm "$D/c/.claude/worktrees/.gitignore"
setup 1 "$D/c" USER_BASE=mine
if [ -d "$LAST" ] && [ ! -e "$D/c/.claude/worktrees/.gitignore" ]; then pass "a project that ignores its worktrees gets no second ignore file"; else fail "a project that ignores its worktrees gets no second ignore file" "$LAST"; fi

git init -q -b main "$D/solo"; git -C "$D/solo" commit -q --allow-empty -m one
setup 1 "$D/solo"
same "no remote: cut from the branch checked out" "$(tip "$LAST" HEAD)" "$(tip "$D/solo" main)"
assert_contains "no remote: says so" "$OUT" "base: main"
same "and the block leaves the shell in the new worktree" "$(cd "$D/solo" && . "$D/block-1.sh" >/dev/null 2>&1 && pwd -P | sed 's/[0-9]*$//')" \
  "$D/solo/.claude/worktrees/horde-"

# A remote added by hand has no origin/HEAD, so nothing names its default branch.
git init -q -b work "$D/hand"; git -C "$D/hand" commit -q --allow-empty -m one; git -C "$D/hand" remote add origin "$D/up"
setup 1 "$D/hand"
assert_contains "a remote with no default branch: cut from the branch checked out, and says so" "$OUT" "base: work"

git -C "$D/solo" worktree add -q "$D/solo/.claude/worktrees/pinned" -b pinned
mkdir -p "$D/solo/.claude/worktrees/pinned/src"
before=$(git -C "$D/solo" worktree list | grep -c .)
for at in . src; do
  setup 1 "$D/solo/.claude/worktrees/pinned/$at"
  same "already pinned, from $at: uses the worktree it is in" "$LAST" "$D/solo/.claude/worktrees/pinned"
done
same "already pinned: adds no worktree" "$(git -C "$D/solo" worktree list | grep -c .)" "$before"

# An agent's worktree starts at the horde's last commit, in a shell that never saw BASE.
P="$D/solo/.claude/worktrees/pinned"
git -C "$P" commit -q --allow-empty -m 'wave 1'
setup 2 "$P" AGENT_NAME=fast
A="$P/.worktrees/agent-fast"
same "an agent's worktree: exit 0" "$ST" 0
same "an agent's worktree: at the horde's last commit" "$(tip "$A" HEAD)" "$(tip "$P" HEAD)"
same "an agent's worktree: on its own branch" "$(branch "$A")" horde/agent-fast
same "an agent's worktree: the block ends by printing its absolute path" "$LAST" "$A"
setup 2 "$P/src" AGENT_NAME=small
same "a second one, from a subdirectory: in the same place" "$LAST" "$P/.worktrees/agent-small"

# The whole of a race: the agents write, the orchestrator commits each tree, then the
# horde's own, then tears it all down. The repository ignores none of these paths.
echo fast > "$A/answer.txt"; echo small > "$P/.worktrees/agent-small/answer.txt"; echo merged > "$P/merged.txt"
same "the horde's own status shows only its own file" "$(git -C "$P" status --porcelain)" "?? merged.txt"
for w in "$A" "$P/.worktrees/agent-small" "$P"; do
  setup 3 "$D" WORKTREE_PATH="$w" TASK_ID=T1
  same "checkpoint of ${w##*/}: exit 0" "$ST" 0
  same "checkpoint of ${w##*/}: leaves it clean" "$(git -C "$w" status --porcelain)" ""
done
same "the horde's commit holds its file and no agent's worktree" "$(git -C "$P" show --name-only --format= HEAD)" merged.txt
same "an agent's commit holds its own" "$(git -C "$A" show --name-only --format= HEAD)" answer.txt
# Git removes a worktree and the ignored files in it without a question, so the horde's
# must not go while an agent's still holds work nobody committed.
echo late > "$P/.worktrees/agent-small/late.txt"
setup 4 "$D/solo" WORKTREE_PATH="$P" HORDE_ROOT="$P" AGENT_WORKTREE_1="$P/.worktrees/agent-small" AGENT_WORKTREE_2="$A"
[ "$ST" -ne 0 ] && pass "the teardown stops at an agent's uncommitted work" || fail "the teardown stops at an agent's uncommitted work" "exit 0"
same "and the work is still there" "$(cat "$P/.worktrees/agent-small/late.txt" 2>/dev/null)" late
setup 3 "$D" WORKTREE_PATH="$P/.worktrees/agent-small" TASK_ID=T1
setup 4 "$D/solo" WORKTREE_PATH="$P" HORDE_ROOT="$P" AGENT_WORKTREE_1="$P/.worktrees/agent-small" AGENT_WORKTREE_2="$A"
same "the teardown, in the order printed: exit 0" "$ST" 0
same "the teardown: no error" "$(cat "$D/err")" ""
same "the teardown: the three worktrees are gone" "$(git -C "$D/solo" worktree list | grep -c 'pinned')" 0
same "the teardown: every branch is kept" "$(git -C "$D/solo" branch --list 'horde/agent-*' pinned --format='%(refname:short)' | tr '\n' ' ')" \
  "horde/agent-fast horde/agent-small pinned "

# The checkpoint runs from anywhere, so a path that is unset or gone must stop it. It
# once committed the unfinished files of the checkout it was started in.
echo mine > "$D/solo/unfinished.txt"
before=$(tip "$D/solo" HEAD)
setup 3 "$D/solo" TASK_ID=T1
[ "$ST" -ne 0 ] && pass "checkpoint with no WORKTREE_PATH: stops" || fail "checkpoint with no WORKTREE_PATH: stops" "exit 0"
setup 3 "$D/solo" WORKTREE_PATH="$P" TASK_ID=T1
assert_contains "checkpoint of a worktree that is gone: says so" "$(cat "$D/err")" "No such file"
same "and the user's checkout has no new commit" "$(tip "$D/solo" HEAD)" "$before"
same "nor a staged file" "$(git -C "$D/solo" status --porcelain -- unfinished.txt)" "?? unfinished.txt"

# A removal that fails part way can leave the folder without its .git. Git then takes the
# checkout around it for the repository, and the user's staged work went into the commit.
H="$D/solo/.claude/worktrees/half"
git -C "$D/solo" worktree add -q "$H" -b half; rm "$H/.git"; echo left > "$H/left.txt"
git -C "$D/solo" add unfinished.txt
setup 3 "$D/solo" WORKTREE_PATH="$H" TASK_ID=T1
[ "$ST" -ne 0 ] && pass "checkpoint of a half-removed worktree: stops" || fail "checkpoint of a half-removed worktree: stops" "exit 0"
assert_contains "and says what is missing" "$(cat "$D/err")" ".git"
assert_not_contains "and shows no commit as the one that holds the work" "$OUT" "$(git -C "$D/solo" rev-parse --short HEAD)"
same "the user's checkout has no new commit" "$(tip "$D/solo" HEAD)" "$before"
same "and their staged file is still only staged" "$(git -C "$D/solo" status --porcelain -- unfinished.txt)" "A  unfinished.txt"

rm -rf "$D"
finish
