#!/usr/bin/env bash
# isolating-horde-workspaces: its two setup blocks, run exactly as printed. A model
# copies them into a shell, and both bugs found in them so far were in the git calls.
set -uo pipefail
. "$(dirname "$0")/lib.sh"

SKILL="$REPO/skills/isolating-horde-workspaces/SKILL.md"
export GIT_AUTHOR_NAME=hordev-test GIT_AUTHOR_EMAIL=test@example.invalid
export GIT_COMMITTER_NAME=hordev-test GIT_COMMITTER_EMAIL=test@example.invalid
export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null
unset USER_BASE BASE HORDE_ROOT AGENT_WORKTREE

D=$(cd -P "$(scratch)" && pwd -P)
block() {  # block <n>: the nth bash block of the skill, to $D/block-<n>.sh
  awk -v want="$1" '/^```bash$/ { n++; on = 1; next } /^```$/ { on = 0 } on && n == want' "$SKILL" > "$D/block-$1.sh"
}
block 1; block 2
assert_contains "the first block creates the horde's worktree" "$(cat "$D/block-1.sh")" 'HORDE_ROOT='
assert_contains "the second creates an agent's" "$(cat "$D/block-2.sh")" 'AGENT_WORKTREE='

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
  case "$LAST" in "$D/a/.claude/worktrees/horde-"*) pass "from $at: the worktree is under the repository's .claude/worktrees" ;;
    *) fail "from $at: the worktree is under the repository's .claude/worktrees" "$LAST $(cat "$D/err")" ;; esac
  case "$(branch "$LAST")" in horde/run-*) pass "from $at: on its own branch" ;; *) fail "from $at: on its own branch" "$(branch "$LAST")" ;; esac
  same "from $at: cut from the remote's default branch" "$(tip "$LAST" HEAD)" "$(tip "$D/a" origin/trunk)"
  same "from $at: tracks nothing, so a push cannot land on the base" "$(upstream "$LAST")" none
  same "from $at: the user's checkout stays on their branch" "$(branch "$D/a")" mine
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

git init -q -b main "$D/solo"; git -C "$D/solo" commit -q --allow-empty -m one
setup 1 "$D/solo"
same "no remote: cut from the branch checked out" "$(tip "$LAST" HEAD)" "$(tip "$D/solo" main)"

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
same "an agent's worktree: exit 0" "$ST" 0
same "an agent's worktree: at the horde's last commit" "$(tip "$P/.claude/worktrees/agent-fast" HEAD)" "$(tip "$P" HEAD)"
same "an agent's worktree: on its own branch" "$(branch "$P/.claude/worktrees/agent-fast")" horde/agent-fast

rm -rf "$D"
finish
