#!/usr/bin/env bash
# evals/run-evals.sh against a fake `claude` placed first on PATH. The real CLI is
# never run: the fake records its arguments, CLAUDECODE and stdin, then prints a
# canned reply.
set -uo pipefail
. "$(dirname "$0")/lib.sh"

RUN="$REPO/evals/run-evals.sh"
T=$(scratch)
mkdir -p "$T/bin" "$T/skills/alpha/overlays" "$T/skills/using-hordev"
printf 'ALPHA SKILL TEXT\n' > "$T/skills/alpha/SKILL.md"
printf 'OVERLAY TEXT xyz\n' > "$T/skills/alpha/overlays/x.md"
printf 'TREE MARKER 7f3\n' > "$T/skills/using-hordev/SKILL.md"

cat > "$T/bin/claude" <<'FAKE'
#!/bin/bash
# Fake claude: records arguments, CLAUDECODE and stdin; sleeps; prints FAKE_REPLY.
d=$FAKE_LOG
mkdir -p "$d/run"
for a in "$@"; do printf '[%s]\n' "$a"; done > "$d/args.$$"
printf 'CLAUDECODE=%s\n' "${CLAUDECODE-unset}" > "$d/env.$$"
{ ls -A | wc -l | tr -d ' '; git rev-parse --show-toplevel 2>/dev/null || echo none; } > "$d/cwd.$$"
cat > "$d/stdin.$$"
touch "$d/run/$$"
ls "$d/run" | wc -l | tr -d ' ' >> "$d/peak"
if grep -q LONG "$d/stdin.$$"; then sleep 0.6; fi
sleep 0.3
rm -f "$d/run/$$"
printf '%s' "${FAKE_REPLY-}"
exit "${FAKE_EXIT-0}"
FAKE
chmod +x "$T/bin/claude"

newdir() { mkdir -p "$T/$1"; printf '%s' "$T/$1"; }

# run_eval <log-dir> <scenario-dir> [runner args...]: sets OUT and RC.
run_eval() {
  local log=$1 scen=$2
  shift 2
  mkdir -p "$log"
  OUT=$(PATH="$T/bin:$PATH" FAKE_LOG="$log" HORDEV_EVAL_SCENARIOS="$scen" bash "$RUN" "$@" 2>&1)
  RC=$?
}

# calls <log-dir>: how many times the fake ran.
calls() {
  local f n=0
  for f in "$1"/stdin.*; do [ -f "$f" ] && n=$((n + 1)); done
  printf '%s' "$n"
}

assert_eq() {
  if [ "$2" = "$3" ]; then pass "$1"; else fail "$1" "expected: $3 | got: $2"; fi
}

last_line() { printf '%s\n' "$1" | tail -n 1; }

export FAKE_REPLY="alpha beta"
unset FAKE_EXIT

# 1. Both required patterns present: ok, exit 0.
d=$(newdir t1)
cat > "$d/ok.md" <<'EOF'
Comment for readers.
---
ID: ok-both
SKILL: alpha
MODEL: sonnet
PROMPT: say alpha and beta
MUST_MATCH: alpha
MUST_MATCH: beta
---
EOF
run_eval "$T/l1" "$d" --skills "$T/skills"
assert_status "(1) both MUST_MATCH present: exit 0" "$RC" 0
# A model is told its folder, branch and recent commits, and a commit subject can
# name the rule under test.
assert_eq "(1) claude starts in an empty folder outside any repository" "$(cat "$T/l1"/cwd.* | tr '\n' ' ')" "0 none "
assert_contains "(1) both MUST_MATCH present: prints ok" "$OUT" "ok    ok-both"

# 2. A required pattern missing: FAIL naming it, reply shown, exit 1.
d=$(newdir t2)
cat > "$d/gamma.md" <<'EOF'
Comment.
---
ID: missing-gamma
SKILL: alpha
MODEL: sonnet
PROMPT: say alpha and beta
MUST_MATCH: alpha
MUST_MATCH: gamma
---
EOF
run_eval "$T/l2" "$d" --skills "$T/skills"
assert_status "(2) MUST_MATCH gamma absent: exit 1" "$RC" 1
assert_contains "(2) names the missing pattern gamma" "$OUT" "missing expected match: gamma"
assert_contains "(2) shows the reply" "$OUT" "| alpha beta"

# 3. A forbidden pattern present: FAIL naming beta.
d=$(newdir t3)
cat > "$d/forbidden.md" <<'EOF'
Comment.
---
ID: forbidden-beta
SKILL: alpha
MODEL: sonnet
PROMPT: say alpha and beta
MUST_MATCH: alpha
MUST_NOT_MATCH: beta
---
EOF
run_eval "$T/l3" "$d" --skills "$T/skills"
assert_status "(3) MUST_NOT_MATCH beta present: exit 1" "$RC" 1
assert_contains "(3) FAIL names beta" "$OUT" "matched forbidden pattern: beta"

# 4. Two MUST_NOT_MATCH lines, only the second matches: FAIL.
d=$(newdir t4)
cat > "$d/two-not.md" <<'EOF'
Comment.
---
ID: second-not-matches
SKILL: alpha
MODEL: sonnet
PROMPT: say alpha and beta
MUST_MATCH: alpha
MUST_NOT_MATCH: gamma
MUST_NOT_MATCH: beta
---
EOF
run_eval "$T/l4" "$d" --skills "$T/skills"
assert_status "(4) second MUST_NOT_MATCH matches: exit 1" "$RC" 1
assert_contains "(4) the second forbidden pattern is named" "$OUT" "forbidden pattern: beta"

# 5. The call: model, safe mode, empty --tools argument, no persistence, CLAUDECODE unset.
d=$(newdir t5)
cat > "$d/call.md" <<'EOF'
Comment.
---
ID: call-shape
SKILL: alpha
MODEL: sonnet
PROMPT: say alpha
MUST_MATCH: alpha
---
EOF
export CLAUDECODE=1
run_eval "$T/l5" "$d" --skills "$T/skills"
unset CLAUDECODE
args=$(cat "$T/l5"/args.*)
assert_contains "(5) called with --model sonnet" "$args" "[sonnet]"
assert_contains "(5) called with --safe-mode" "$args" "[--safe-mode]"
assert_contains "(5) called with --no-session-persistence" "$args" "[--no-session-persistence]"
assert_eq "(5) --tools is followed by an empty argument" \
  "$(awk 'p=="[--tools]"{print; exit} {p=$0}' "$T/l5"/args.*)" "[]"
assert_eq "(5) CLAUDECODE unset in the fake, though exported to the runner" \
  "$(cat "$T/l5"/env.*)" "CLAUDECODE=unset"

# 6. --skills reads SKILL.md from the given tree, not the repository.
d=$(newdir t6)
cat > "$d/tree.md" <<'EOF'
Comment.
---
ID: tree-skill
SKILL: using-hordev
MODEL: sonnet
PROMPT: say ok
MUST_MATCH: ok
---
EOF
repo_last=$(grep -v '^$' "$REPO/skills/using-hordev/SKILL.md" | grep -v '^---$' | tail -n 1)
run_eval "$T/l6" "$d" --skills "$T/skills"
stdin6=$(cat "$T/l6"/stdin.*)
assert_contains "(6) stdin carries the --skills tree's SKILL.md" "$stdin6" "TREE MARKER 7f3"
assert_not_contains "(6) stdin does not carry the repository's SKILL.md" "$stdin6" "$repo_last"

# 7. WITH overlay: its text is sent when present; a missing overlay is skipped.
d=$(newdir t7)
cat > "$d/with.md" <<'EOF'
Comment.
---
ID: with-overlay
SKILL: alpha
MODEL: sonnet
PROMPT: say ok
WITH: overlays/x.md
MUST_MATCH: ok
---
ID: without-overlay
SKILL: alpha
MODEL: sonnet
PROMPT: say ok
WITH: overlays/absent.md
MUST_MATCH: ok
---
EOF
export FAKE_REPLY="ok"
run_eval "$T/l7" "$d" --skills "$T/skills"
stdin7=$(cat "$T/l7"/stdin.*)
assert_contains "(7) WITH overlay text is in the stdin" "$stdin7" "OVERLAY TEXT xyz"
assert_status "(7) a missing WITH overlay still runs and passes" "$RC" 0
assert_contains "(7) and the report says which overlay was missing" "$OUT" "without-overlay (alpha on sonnet), without overlays/absent.md"
export FAKE_REPLY="alpha beta"

# 8. A skill missing from the --skills tree: FAIL naming it; the fake is not called for it.
d=$(newdir t8)
cat > "$d/noskill.md" <<'EOF'
Comment.
---
ID: no-such-skill
SKILL: beta
MODEL: sonnet
PROMPT: say ok
MUST_MATCH: ok
---
EOF
run_eval "$T/l8" "$d" --skills "$T/skills"
assert_status "(8) missing skill: exit 1" "$RC" 1
assert_contains "(8) FAIL names the missing skill beta" "$OUT" "missing skill beta"
assert_eq "(8) the fake is not called for a missing skill" "$(calls "$T/l8")" "0"

# 9. --dry-run: never calls the fake; fails on the four defects, passes a clean set.
d=$(newdir t9a)
cat > "$d/noprompt.md" <<'EOF'
Comment.
---
ID: no-prompt
SKILL: alpha
MODEL: sonnet
MUST_MATCH: ok
---
EOF
run_eval "$T/l9a" "$d" --dry-run --skills "$T/skills"
assert_status "(9) dry run: no PROMPT exits 1" "$RC" 1
assert_contains "(9) dry run: no PROMPT names the file" "$OUT" "noprompt.md"
assert_eq "(9) dry run never calls the fake (no PROMPT)" "$(calls "$T/l9a")" "0"

d=$(newdir t9b)
cat > "$d/nomust.md" <<'EOF'
Comment.
---
ID: no-must
SKILL: alpha
MODEL: sonnet
PROMPT: say ok
---
EOF
run_eval "$T/l9b" "$d" --dry-run --skills "$T/skills"
assert_status "(9) dry run: no MUST_MATCH exits 1" "$RC" 1
assert_contains "(9) dry run: no MUST_MATCH names the file" "$OUT" "nomust.md"

d=$(newdir t9c)
cat > "$d/dup-a.md" <<'EOF'
Comment.
---
ID: same-id
SKILL: alpha
MODEL: sonnet
PROMPT: say ok
MUST_MATCH: ok
---
EOF
cat > "$d/dup-b.md" <<'EOF'
Comment.
---
ID: same-id
SKILL: alpha
MODEL: sonnet
PROMPT: say ok
MUST_MATCH: ok
---
EOF
run_eval "$T/l9c" "$d" --dry-run --skills "$T/skills"
assert_status "(9) dry run: duplicate ID exits 1" "$RC" 1
assert_contains "(9) dry run: duplicate ID names both files" "$OUT" "dup-b.md"

d=$(newdir t9d)
cat > "$d/badpat.md" <<'EOF'
Comment.
---
ID: bad-pattern
SKILL: alpha
MODEL: sonnet
PROMPT: say ok
MUST_MATCH: (
---
EOF
run_eval "$T/l9d" "$d" --dry-run --skills "$T/skills"
assert_status "(9) dry run: pattern grep rejects exits 1" "$RC" 1
assert_contains "(9) dry run: bad pattern names the file" "$OUT" "badpat.md"

d=$(newdir t9e)
cat > "$d/clean.md" <<'EOF'
Comment.
---
ID: clean
SKILL: alpha
MODEL: sonnet
PROMPT: say ok
MUST_MATCH: ok
---
EOF
run_eval "$T/l9e" "$d" --dry-run --skills "$T/skills"
assert_status "(9) dry run: clean set exits 0" "$RC" 0
assert_eq "(9) dry run never calls the fake (clean set)" "$(calls "$T/l9e")" "0"

# 10. The fake exits 1 and prints nothing: FAIL with "no reply".
d=$(newdir t10)
cat > "$d/silent.md" <<'EOF'
Comment.
---
ID: silent
SKILL: alpha
MODEL: sonnet
PROMPT: say ok
MUST_MATCH: ok
---
EOF
FAKE_REPLY="" FAKE_EXIT=1 run_eval "$T/l10" "$d" --skills "$T/skills"
assert_status "(10) empty reply: exit 1" "$RC" 1
assert_contains "(10) empty reply: FAIL with no reply" "$OUT" "no reply"

# 11. --jobs 2 with 5 scenarios: at most 2 at once, output in scenario order even
# though the first one sleeps longest.
d=$(newdir t11)
cat > "$d/five.md" <<'EOF'
Comment.
---
ID: p1
SKILL: alpha
MODEL: sonnet
PROMPT: LONG say alpha
MUST_MATCH: alpha
---
ID: p2
SKILL: alpha
MODEL: sonnet
PROMPT: say alpha
MUST_MATCH: alpha
---
ID: p3
SKILL: alpha
MODEL: sonnet
PROMPT: say alpha
MUST_MATCH: alpha
---
ID: p4
SKILL: alpha
MODEL: sonnet
PROMPT: say alpha
MUST_MATCH: alpha
---
ID: p5
SKILL: alpha
MODEL: sonnet
PROMPT: say alpha
MUST_MATCH: alpha
---
EOF
export FAKE_REPLY="alpha"
run_eval "$T/l11" "$d" --skills "$T/skills" --jobs 2
assert_status "(11) five scenarios with --jobs 2: exit 0" "$RC" 0
assert_eq "(11) at most 2 fakes at once, exactly 2 reached" \
  "$(sort -n "$T/l11/peak" | tail -n 1)" "2"
assert_eq "(11) output in scenario order" \
  "$(printf '%s\n' "$OUT" | awk '/^  ok /{printf "%s ", $2}')" "p1 p2 p3 p4 p5 "

# 12. An id filter runs only the matching scenarios.
d=$(newdir t12)
cat > "$d/two.md" <<'EOF'
Comment.
---
ID: alpha-one
SKILL: alpha
MODEL: sonnet
PROMPT: say ok
MUST_MATCH: ok
---
ID: alpha-two
SKILL: alpha
MODEL: sonnet
PROMPT: say ok
MUST_MATCH: ok
---
EOF
export FAKE_REPLY="ok"
run_eval "$T/l12" "$d" --skills "$T/skills" two
assert_eq "(12) id filter runs one scenario" "$(calls "$T/l12")" "1"
assert_contains "(12) id filter runs the matching scenario" "$OUT" "ok    alpha-two"

# 12b. A skill's name selects all of its scenarios and nobody else's.
d=$(newdir t12b)
cat > "$d/both.md" <<'EOF'
Comment.
---
ID: one
SKILL: alpha
MODEL: sonnet
PROMPT: first
MUST_MATCH: alpha
---
ID: two
SKILL: alpha
MODEL: sonnet
PROMPT: second
MUST_MATCH: alpha
---
ID: three
SKILL: using-hordev
MODEL: sonnet
PROMPT: third
MUST_MATCH: alpha
---
EOF
run_eval "$T/l12b" "$d" --skills "$T/skills" alpha
assert_eq "(12b) a skill name runs all of its scenarios" "$(calls "$T/l12b")" "2"
assert_not_contains "(12b) and none of another skill's" "$OUT" "three"

# 13. The last line counts the run.
d=$(newdir t13)
cat > "$d/counts.md" <<'EOF'
Comment.
---
ID: count-ok
SKILL: alpha
MODEL: sonnet
PROMPT: say ok
MUST_MATCH: alpha
---
ID: count-fail
SKILL: alpha
MODEL: sonnet
PROMPT: say ok
MUST_MATCH: gamma
---
EOF
export FAKE_REPLY="alpha"
run_eval "$T/l13" "$d" --skills "$T/skills"
assert_eq "(13) last line reads <n> passed, <m> failed" "$(last_line "$OUT")" "1 passed, 1 failed"

# 14. The real scenario set validates offline, and no scenario is skipped.
OUT=$(HORDEV_EVAL_SCENARIOS= bash "$RUN" --dry-run 2>&1)
RC=$?
ids=$(cat "$REPO"/evals/scenarios/*.md | grep -c '^ID:')
assert_status "(14) real set: --dry-run exits 0" "$RC" 0
assert_eq "(14) real set: every ID line is counted as a scenario" "$(last_line "$OUT")" "$ids passed, 0 failed"

rm -rf "$T"
finish
