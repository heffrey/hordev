#!/usr/bin/env bash
# hooks/reflect.sh: run logs in git worktrees anywhere, one project per repository.
set -uo pipefail
. "$(dirname "$0")/lib.sh"

HOOK="${HOOK:-$REPO/hooks/reflect.sh}"
OLD=202001010000
OLDER=201901010000
SENTENCE='Dispatch one sonnet agent with the improving-hordev skill text and the run log paths. It appends to ~/.claude/hordev/proposed-amendments.md under a heading naming the project, and edits no skill; you apply or decline what it proposes.'

# A machine with no git identity or hostile global config must pass.
export GIT_AUTHOR_NAME=hordev-test GIT_AUTHOR_EMAIL=test@example.invalid
export GIT_COMMITTER_NAME=hordev-test GIT_COMMITTER_EMAIL=test@example.invalid
export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null

phys() { (cd -P "$1" && pwd -P); }                 # macOS mktemp paths are symlinks; compare physical ones
tmp() { phys "$(scratch)"; }
mkrepo() { git init -q "$1" && git -C "$1" -c commit.gpgsign=false commit -q --allow-empty -m init; }
addwt() { git -C "$1" worktree add -q --detach "$2"; }     # addwt <repo> <new worktree path>

N=0
entry() {  # entry [class]; every call writes a distinct entry
  N=$((N + 1))
  printf 'EVENT: worktree fixture %s\nSKILL: horde-qa\nCOST: one-off\nCLASS: %s\nRULE:\n---\n' "$N" "${1:-other}"
}
logat() { mkdir -p "$1/.hordev"; entry "${2:-other}" > "$1/.hordev/run-log.md"; }   # logat <dir> [class]

# hook <project dir> [extra env assignments]: sets out, err, st. HORDEV_HOME is $H.
hook() {
  local p=$1; shift
  out=$(printf '{}' | env CLAUDE_PROJECT_DIR="$p" HORDEV_HOME="$H" "$@" bash "$HOOK" 2>"$H.err"); st=$?
  err=$(cat "$H.err")
}
count() {  # count <needle> <haystack>: non-overlapping occurrences, bash only
  local rest=${2//"$1"/}
  echo $(( (${#2} - ${#rest}) / ${#1} ))
}

# Unit 1: a worktree outside .claude/worktrees is found, once, and then reflected.
S=$(tmp); H=$(scratch)
mkrepo "$S/repo"; addwt "$S/repo" "$S/wt-a"; logat "$S/wt-a"
hook "$S/repo"
assert_contains "out-of-tree worktree log triggers reflection" "$out" '"decision":"block"'
assert_contains "lead names it by absolute path" "$out" "hordev: run log grew since the last reflection ($S/wt-a/.hordev/run-log.md)."
assert_contains "reason still quotes the Reflect sentence" "$out" "$SENTENCE"
assert_empty "git writes nothing to stderr" "$err"
assert_status "exit 0" "$st" 0
[ -e "$S/wt-a/.hordev/.reflected" ] && pass "stamp written beside it" || fail "stamp written beside it"
assert_contains "index lists it" "$(cat "$H/runs.md")" "$S/wt-a/.hordev/run-log.md"
hook "$S/repo"
assert_empty "unchanged log is silent on the next Stop" "$out"
[ "$(grep -cxF "$S/wt-a/.hordev/run-log.md" "$H/runs.md")" = 1 ] && pass "index holds it once after two Stops" || fail "index holds it once after two Stops"

# Unit 2: reachable by glob and by git means reported once, in the order main, glob, git.
# Run plainly, then through a symlink to the same directory (git reports the real path).
for via in real link; do
  S=$(tmp); H=$(scratch)
  mkdir "$S/real"; ln -s real "$S/link"
  mkrepo "$S/real/repo"
  addwt "$S/real/repo" "$S/real/repo/.claude/worktrees/w"
  addwt "$S/real/repo" "$S/real/wt-out"
  logat "$S/real/repo"; logat "$S/real/repo/.claude/worktrees/w"; logat "$S/real/wt-out"
  hook "$S/$via/repo"
  assert_contains "$via: each log named once, main then glob then git" "$out" \
    "(.hordev/run-log.md, .claude/worktrees/w/.hordev/run-log.md, $S/real/wt-out/.hordev/run-log.md)."
  n=$(count '.hordev/run-log.md' "$out")
  assert_status "$via: three logs, three mentions in the whole reason" "$n" 3
  n=$(grep -c . "$H/runs.md")
  assert_status "$via: three index lines" "$n" 3
  assert_empty "$via: no stderr" "$err"
done

# Unit 3: two worktrees of one repository are one project in the dormancy tally.
# seed <worktree dir> <class>: a reflected log, indexed.
seed() {
  logat "$1" "$2"
  touch -t "$OLDER" "$1/.hordev/run-log.md"; touch -t "$OLD" "$1/.hordev/.reflected"
  printf '%s\n' "$1/.hordev/run-log.md" >> "$H/runs.md"
}
CL=(agent-git format-drift budget-overrun green-but-broken write-collision dispatch-gap)   # six classes, none twice
CONV='HORDEV_CONVERGE_RUNS=6 HORDEV_CONVERGE_PROJECTS=3'

# Two repositories, six logs, four of them out of tree: two projects, not converged.
S=$(tmp); H=$(scratch); : > "$H/runs.md"
mkrepo "$S/a"; mkrepo "$S/b"
addwt "$S/a" "$S/a/.claude/worktrees/a1"; addwt "$S/a" "$S/a/.claude/worktrees/a2"
addwt "$S/a" "$S/wt-a3"; addwt "$S/a" "$S/wt-a4"
addwt "$S/b" "$S/wt-b1"; addwt "$S/b" "$S/wt-b2"
i=0
for d in "$S/a/.claude/worktrees/a1" "$S/a/.claude/worktrees/a2" "$S/wt-a3" "$S/wt-a4" "$S/wt-b1" "$S/wt-b2"; do
  seed "$d" "${CL[$i]}"; i=$((i + 1))
done
hook "$S/a" $CONV
assert_empty "two repositories are not three projects: silent, not converged" "$out"
[ ! -e "$H/dormant" ] && pass "no dormant marker" || fail "no dormant marker"

# Three repositories, two out-of-tree worktrees each: three projects, converged.
S=$(tmp); H=$(scratch); : > "$H/runs.md"
i=0
for r in a b c; do
  mkrepo "$S/$r"
  for w in 1 2; do
    addwt "$S/$r" "$S/wt-$r$w"
    seed "$S/wt-$r$w" "${CL[$i]}"; i=$((i + 1))
  done
done
hook "$S/a" $CONV
assert_contains "three repositories converge" "$out" "The last 6 run logs, across 3 projects, have no failure class"
[ -e "$H/dormant" ] && pass "dormant marker written" || fail "dormant marker written"

# Unit 4: paths with a space, non-ASCII bytes, and a newline.
S=$(tmp); H=$(scratch)
mkrepo "$S/repo"
accent=$(printf 'caf\303\251')
addwt "$S/repo" "$S/my wt"; logat "$S/my wt"
addwt "$S/repo" "$S/wt-$accent"; logat "$S/wt-$accent"
nlp="$S/nl"$'\n'"wt"
addwt "$S/repo" "$nlp"; logat "$nlp"
hook "$S/repo"
assert_contains "space in a path" "$out" "$S/my wt/.hordev/run-log.md"
assert_contains "non-ASCII in a path" "$out" "$S/wt-$accent/.hordev/run-log.md"
assert_json "payload is valid JSON" "$out"
n=$(count '.hordev/run-log.md' "$out")
assert_status "the newline path is skipped: two mentions, not three" "$n" 2
assert_status "and not indexed: two index lines" "$(grep -c . "$H/runs.md")" 2
[ ! -e "$S/.reflected" ] && [ ! -e "$S/wt/.reflected" ] && pass "no stamp written for a fragment of the newline path" || fail "no stamp written for a fragment of the newline path"
assert_status "exit 0" "$st" 0

# Unit 5: a worktree registered with git whose directory was deleted.
S=$(tmp); H=$(scratch)
mkrepo "$S/repo"
addwt "$S/repo" "$S/wt-gone"; logat "$S/wt-gone"
addwt "$S/repo" "$S/wt-live"; logat "$S/wt-live"
rm -rf "$S/wt-gone"
hook "$S/repo"
assert_contains "the live worktree is still found" "$out" "($S/wt-live/.hordev/run-log.md)."
assert_not_contains "the deleted one is not named" "$out" "wt-gone"
assert_not_contains "nor indexed" "$(cat "$H/runs.md")" "wt-gone"
assert_empty "no stderr" "$err"
assert_status "exit 0" "$st" 0

# Unit 6: git missing from PATH behaves as 0.9.0: only the glob finds logs.
S=$(tmp); H=$(scratch)
mkdir "$S/bin"
ln -s /usr/bin/* "$S/bin/" 2>/dev/null; ln -s /bin/* "$S/bin/" 2>/dev/null; rm -f "$S/bin/git"
mkrepo "$S/repo"; addwt "$S/repo" "$S/repo/.claude/worktrees/in"; addwt "$S/repo" "$S/wt-out"
logat "$S/repo/.claude/worktrees/in"; logat "$S/wt-out"
[ -z "$(env PATH="$S/bin" /bin/sh -c "command -v git")" ] && pass "precondition: git is not on the test PATH" || fail "precondition: git is not on the test PATH"
out=$(printf '{}' | CLAUDE_PROJECT_DIR="$S/repo" HORDEV_HOME="$H" PATH="$S/bin" /bin/bash "$HOOK" 2>"$H.err"); st=$?; err=$(cat "$H.err")
assert_contains "the glob still finds the in-tree log" "$out" "(.claude/worktrees/in/.hordev/run-log.md)."
assert_not_contains "the out-of-tree log is not found" "$out" "wt-out"
assert_empty "no stderr" "$err"
assert_status "exit 0" "$st" 0

# Unit 7: a directory that is not a repository behaves as 0.9.0.
S=$(tmp); H=$(scratch)
logat "$S/.claude/worktrees/in"
hook "$S"
assert_contains "glob result unchanged outside git" "$out" "hordev: run log grew since the last reflection (.claude/worktrees/in/.hordev/run-log.md)."
assert_empty "no 'not a git repository' on stderr" "$err"

# Unit 8: a project that is a subdirectory of a repository does not borrow the repository's worktrees.
S=$(tmp); H=$(scratch)
mkrepo "$S/repo"; mkdir "$S/repo/sub"; addwt "$S/repo" "$S/wt-out"; logat "$S/wt-out"
hook "$S/repo/sub"
assert_empty "enclosing repository's worktree log is not this project's" "$out"

# Unit 9: a session whose project is a linked worktree outside .claude/worktrees finds the main checkout's log.
S=$(tmp); H=$(scratch)
mkrepo "$S/repo"; addwt "$S/repo" "$S/wt-b"; logat "$S/repo"; logat "$S/wt-b"
hook "$S/wt-b"
assert_contains "own log first, main checkout's by absolute path" "$out" "(.hordev/run-log.md, $S/repo/.hordev/run-log.md)."

# Unit 9b: git before 2.36 has no "worktree list -z" and exits with a usage error.
S=$(tmp); H=$(scratch); mkdir "$S/bin"
real_git=$(command -v git)
printf '#!/bin/bash\nfor a in "$@"; do [ "$a" = -z ] && { echo "error: unknown switch z" >&2; exit 129; }; done\nexec "%s" "$@"\n' "$real_git" > "$S/bin/git"
chmod +x "$S/bin/git"
mkrepo "$S/repo"; addwt "$S/repo" "$S/wt old git"; logat "$S/wt old git"
hook "$S/repo" PATH="$S/bin:$PATH"
assert_contains "git without -z: the out-of-tree worktree is still found" "$out" "($S/wt old git/.hordev/run-log.md)"
assert_empty "git without -z: no stderr" "$err"

# Unit 10: the header says the hook calls git, and keeps its no-python rule.
header=$(sed -n '1,/^set -/p' "$HOOK")
assert_contains "header names git worktree list" "$header" "git worktree list"
assert_contains "header keeps the no-python rule" "$header" "Never python, node, or jq"

finish
