#!/usr/bin/env bash
set -uo pipefail
. "$(dirname "$0")/lib.sh"          # tests/lib.sh: scratch pass fail assert_* finish
. "$REPO/hooks/lib.sh"              # real_path wave_is_open wave_surfaces wave_roots
GATE="$REPO/skills/dispatching-hordes/check-dispatch.sh"
assert_eq() { if [ "$2" = "$3" ]; then pass "$1"; else fail "$1" "expected: $3 | got: $2"; fi; }

# The test's own shell may have a session id; every run states it.
run()       { OUT=$(env -u CLAUDE_CODE_SESSION_ID bash "$GATE" "$@" 2>/dev/null); ST=$?; split; }
run_err()   { ERR=$(env -u CLAUDE_CODE_SESSION_ID bash "$GATE" "$@" 2>&1 >/dev/null); ST=$?; }
run_as()    { local s=$1; shift; OUT=$(CLAUDE_CODE_SESSION_ID=$s bash "$GATE" "$@" 2>/dev/null); ST=$?; split; }
# A clean run prints one line, then what each prompt may write. The units below are
# about the line, in OUT; W25 is about the list, in LIST.
split()     { LIST=""; case "$OUT" in 'wave '*$'\n'*) LIST=${OUT#*$'\n'}; OUT=${OUT%%$'\n'*} ;; esac; }

mk_wave() {   # fresh worktree W with a ledger and two clean prompts
  W=$(real_path "$(scratch)"); D=$W/.hordev/dispatch
  mkdir -p "$D" "$W/src"
  printf '# Assumptions\n\n## HV-001: x\n\nStatus: open\n---\n' > "$W/.hordev/assumptions.md"
  prompt a.md 'src/a.ts' 'test/a.test.ts'
  prompt b.md 'src/b.ts' 'test/b.test.ts'
}
prompt() {    # prompt <name> <bullet text>...  -> 7 lines for two bullets, bullets from line 5
  local n=$1 b; shift
  { printf 'TASK: build %s\nWORKTREE: %s\n\nOUTPUT — your entire write surface:\n' "$n" "$W"
    for b in "$@"; do printf -- '- %s\n' "$b"; done
    printf 'Touch nothing else.\n'; } > "$D/$n"
}

# --- helpers for the units below (not part of the design's fixture)
assert_absent() { if [ -e "$2" ]; then fail "$1" "exists: $2"; else pass "$1"; fi; }
assert_present() { if [ -e "$2" ]; then pass "$1"; else fail "$1" "missing: $2"; fi; }
assert_bytes() {   # assert_bytes <name> <file> <exact expected text, newlines included>
  local got want
  got=$(cat "$2" 2>/dev/null; printf x); want=$(printf '%s' "$3"; printf x)
  if [ "$got" = "$want" ]; then pass "$1"; else fail "$1" "expected bytes: $3 | got: $(cat "$2" 2>/dev/null)"; fi
}
expect_check() {   # expect_check <id> <expected stdout> <expected status> <check args...>
  local id=$1 want=$2 st=$3; shift 3
  run check "$@"
  assert_eq "$id: stdout" "$OUT" "$want"
  assert_eq "$id: status" "$ST" "$st"
}

# --- W1: check passes and writes nothing
mk_wave
run check "$W" a.md b.md
assert_eq "W1 check: stdout" "$OUT" "wave ok: 2 prompts, 4 surfaces"
assert_eq "W1 check: status 0" "$ST" 0
assert_absent "W1 check: writes no marker" "$D/.active"

# --- W2: check leaves an existing marker alone
mk_wave
printf 'session old\nprompt zzz.md\n' > "$D/.active"
run check "$W" a.md b.md
assert_bytes "W2 check (clean): existing marker untouched" "$D/.active" $'session old\nprompt zzz.md\n'
prompt k.md 'src/a.ts' 'x, y'
run check "$W" a.md k.md
assert_bytes "W2 check (problems): existing marker untouched" "$D/.active" $'session old\nprompt zzz.md\n'

# --- W3: open writes the marker and nothing else
mk_wave
run_as s1 open "$W" a.md b.md
assert_eq "W3 open: stdout" "$OUT" "wave open: 2 prompts, 4 surfaces"
assert_eq "W3 open: status 0" "$ST" 0
assert_bytes "W3 open: marker is session and prompts" "$D/.active" $'session s1\nprompt a.md\nprompt b.md\n'
assert_eq "W3 open: no temporary file left behind" "$(LC_ALL=C ls -A "$D")" $'.active\na.md\nb.md'

# --- W4: the session id is - when unset or empty
mk_wave
run open "$W" a.md
assert_eq "W4 unset session: first line" "$(head -n 1 "$D/.active")" "session -"
assert_eq "W4 unset session: second line" "$(sed -n 2p "$D/.active")" "prompt a.md"
rm "$D/.active"
OUT=$(CLAUDE_CODE_SESSION_ID= bash "$GATE" open "$W" a.md 2>/dev/null); ST=$?
assert_eq "W4 empty session: status 0" "$ST" 0
assert_eq "W4 empty session: first line" "$(head -n 1 "$D/.active")" "session -"
assert_eq "W4 empty session: second line" "$(sed -n 2p "$D/.active")" "prompt a.md"

# --- W5: what open writes is what lib.sh reads
mk_wave
run_as s1 open "$W" a.md b.md
wave_is_open "$W" s1; assert_eq "W5 wave_is_open for the session: exit 0" "$?" 0
wave_is_open "$W" s2; assert_eq "W5 wave_is_open for another session: exit 1" "$?" 1
assert_eq "W5 wave_surfaces reads the marker's prompts" "$(wave_surfaces "$W")" \
  $'src/a.ts\ntest/a.test.ts\nsrc/b.ts\ntest/b.test.ts'
run open "$W" a.md
wave_is_open "$W" anything; assert_eq "W5 unset session matches any session" "$?" 0

# --- W6: a retry replaces the prompt list, session included
mk_wave
run_as s1 open "$W" a.md b.md
prompt b2.md 'src/b.ts' 'test/b2.test.ts'
run_as s2 open "$W" a.md b2.md
assert_eq "W6 retry: stdout" "$OUT" "wave open: 2 prompts, 4 surfaces"
assert_eq "W6 retry: status 0" "$ST" 0
assert_bytes "W6 retry: marker holds the new session and list" "$D/.active" $'session s2\nprompt a.md\nprompt b2.md\n'
assert_not_contains "W6 retry: b.md's test file is no longer a surface" "$(wave_surfaces "$W")" "test/b.test.ts"
assert_contains "W6 retry: b2.md's test file is a surface" "$(wave_surfaces "$W")" "test/b2.test.ts"

# --- W7: close removes the marker, only the marker
mk_wave
run_as s1 open "$W" a.md b.md
run close "$W"
assert_eq "W7 close: stdout" "$OUT" "wave closed"
assert_eq "W7 close: status 0" "$ST" 0
assert_absent "W7 close: marker gone" "$D/.active"
assert_present "W7 close: a.md remains" "$D/a.md"
assert_present "W7 close: b.md remains" "$D/b.md"
assert_eq "W7 close: wave_roots prints nothing" "$(wave_roots "$W" s1)" ""
run close "$W"
assert_eq "W7 close again: stdout" "$OUT" "no wave open"
assert_eq "W7 close again: status 0" "$ST" 0
run close "$W/missing"
assert_eq "W7 close of a missing worktree: stdout" "$OUT" "no wave open"
assert_eq "W7 close of a missing worktree: status 0" "$ST" 0

# --- W8: class 1 alone, one line per bad bullet, exit 1
w8() {   # w8 <id> <bullet> <expected line>
  mk_wave
  prompt p.md "$2"
  run check "$W" p.md
  assert_eq "$1: stdout" "$OUT" "$3"
  assert_eq "$1: status 1" "$ST" 1
}
w8 "W8 two paths in one bullet" 'src/a.ts, src/b.ts (all new)' \
  'p.md:5: one path per bullet, with any note after an em dash: src/a.ts, src/b.ts (all new)'
w8 "W8 absolute path outside the worktree" '/somewhere/else/x.ts' \
  'p.md:5: absolute path outside this worktree: /somewhere/else/x.ts'
w8 "W8 path climbs with .." '../x.ts' 'p.md:5: path climbs out with ..: ../x.ts'
w8 "W8 prose after a path with no dash" 'delete src/.gitkeep once the JSON exists' \
  'p.md:5: one path per bullet, with any note after an em dash: delete src/.gitkeep once the JSON exists'

# Two that only the disk can tell. The agent of the first was refused every file in it.
mk_wave; mkdir -p "$W/src/widgets" "$W/app/[id]"; : > "$W/src/real.ts"
prompt p.md 'src/widgets' 'src/real.ts/' 'app/[id]' 'src/widgets/' 'src/real.ts' 'src/new' 'src/*'
run check "$W" p.md
assert_eq "W8 a folder without its slash, a file with one: stdout" "$OUT" 'p.md:5: a folder; write src/widgets/ for everything in it
p.md:6: a file, not a folder: src/real.ts
p.md:7: a folder; write app/[id]/ for everything in it'
assert_eq "W8 a folder without its slash: status 1" "$ST" 1

# --- W9: class 1 for the whole prompt is line 0
mk_wave
printf 'TASK: x\nWORKTREE: %s\n' "$W" > "$D/d.md"
printf 'TASK: x\nWORKTREE: %s\n\nOUTPUT:\nTouch nothing.\n' "$W" > "$D/d2.md"
run check "$W" d.md
assert_eq "W9 no OUTPUT block: stdout" "$OUT" "d.md:0: no OUTPUT block"
assert_eq "W9 no OUTPUT block: status 1" "$ST" 1
run check "$W" d2.md
assert_eq "W9 empty OUTPUT block: stdout" "$OUT" \
  "d2.md:0: OUTPUT block lists no paths; give each its own - bullet, or leave a task that writes nothing out of the wave"
assert_eq "W9 empty OUTPUT block: status 1" "$ST" 1

# --- W10: class 2, two prompts own one path
mk_wave; prompt e.md 'src/a.ts'
expect_check "W10 e.md: two literal paths" "e.md:5: a.md and e.md both own src/a.ts" 1 "$W" a.md e.md

mk_wave; prompt f.md 'src/**'
expect_check "W10 f.md: glob earlier covers literal later" "f.md:5: a.md and f.md both own src/a.ts" 1 "$W" a.md f.md
expect_check "W10 f.md first: glob later covers literal earlier" "a.md:5: f.md and a.md both own src/a.ts" 1 "$W" f.md a.md

mk_wave; prompt g.md 'docs/guide.md'; prompt h.md 'docs/'
expect_check "W10 h.md: trailing slash covers a literal" "h.md:5: g.md and h.md both own docs/guide.md" 1 "$W" g.md h.md

mk_wave; prompt i.md 'docs/日本語.md'; prompt j.md 'docs/日本人.md'
OUT=$(LC_ALL=en_US.UTF-8 bash "$GATE" check "$W" i.md j.md 2>/dev/null); ST=$?; split
assert_eq "W10 two names in Japanese, in a UTF-8 locale: no overlap" "$OUT" "wave ok: 2 prompts, 2 surfaces"

mk_wave; prompt i.md 'admin/**'; prompt j.md 'admin/**'
expect_check "W10 j.md: identical globs" "j.md:5: i.md and j.md both own admin/**" 1 "$W" i.md j.md

mk_wave; prompt e3.md 'src/a.ts' 'test/a.test.ts'
expect_check "W10 e3.md: two bullets, two lines" \
  $'e3.md:5: a.md and e3.md both own src/a.ts\ne3.md:6: a.md and e3.md both own test/a.test.ts' 1 "$W" a.md e3.md

# --- W11: class 2 must not over-match
mk_wave; prompt q1.md 'src/a.ts'; prompt q2.md 'src/a.tsx'
expect_check "W11 a.ts and a.tsx do not overlap" "wave ok: 2 prompts, 2 surfaces" 0 "$W" q1.md q2.md

mk_wave; prompt q1.md 'src/a'; prompt q2.md 'src/ab/c.ts'
expect_check "W11 src/a and src/ab/c.ts do not overlap" "wave ok: 2 prompts, 2 surfaces" 0 "$W" q1.md q2.md

mk_wave; prompt q1.md 'src/*.ts'; prompt q2.md 'src/deep/x.ts'
expect_check "W11 one-level glob does not cross a slash" "wave ok: 2 prompts, 2 surfaces" 0 "$W" q1.md q2.md

mk_wave; prompt q1.md 'src/**'; prompt q2.md 'test/**'
expect_check "W11 disjoint globs" "wave ok: 2 prompts, 2 surfaces" 0 "$W" q1.md q2.md

mk_wave; prompt q1.md 'src/a.ts' 'src/a.ts'
expect_check "W11 one prompt repeating a path is not a conflict" "wave ok: 1 prompts, 2 surfaces" 0 "$W" q1.md

# --- W12: class 3, the WORKTREE line
mk_wave
ALIAS=$(scratch)/alias; ln -s "$W" "$ALIAS"
w12() {   # w12 <id> <line 2 of the prompt> <expected stdout> <expected status>
  printf 'TASK: x\n%s\n\nOUTPUT:\n- src/x.ts\n' "$2" > "$D/m.md"
  expect_check "$1" "$3" "$4" "$W" m.md
}
w12 "W12 no WORKTREE line" "" "m.md:0: no WORKTREE: line" 1
w12 "W12 Worktree in another case is not the line" "Worktree: $W" "m.md:0: no WORKTREE: line" 1
w12 "W12 WORKTREE names another directory" "WORKTREE: $W-other" "m.md:2: WORKTREE names $W-other, not $W" 1
w12 "W12 note in parentheses after the path" "WORKTREE: $W (work at this absolute path)" "wave ok: 1 prompts, 1 surfaces" 0
w12 "W12 note after an em dash" "WORKTREE: $W — the shared worktree" "wave ok: 1 prompts, 1 surfaces" 0
w12 "W12 trailing slash" "WORKTREE: $W/" "wave ok: 1 prompts, 1 surfaces" 0
w12 "W12 symlink to the worktree" "WORKTREE: $ALIAS" "wave ok: 1 prompts, 1 surfaces" 0
w12 "W12 path in backticks" "WORKTREE: \`$W\`" "wave ok: 1 prompts, 1 surfaces" 0
w12 "W12 path in backticks, with a note" "WORKTREE: \`$W\` (absolute)" "wave ok: 1 prompts, 1 surfaces" 0

# --- W13: class 4, an ID the ledger does not define
mk_wave
printf 'TASK: see ZZ-999 and HV-001\nWORKTREE: %s\n\nOUTPUT:\n- src/p4.ts\n' "$W" > "$D/p4.md"
expect_check "W13 undefined ID in a prompt" "p4.md:1: ZZ-999 is cited but has no entry in the ledger" 1 "$W" p4.md
expect_check "W13 trailing slash on the worktree" "p4.md:1: ZZ-999 is cited but has no entry in the ledger" 1 "$W/" p4.md

# --- W14: class 4 reaches artifacts outside the wave
mk_wave
mkdir -p "$W/.hordev/tdds"; printf 'a\nb\nsee ZZ-998\n' > "$W/.hordev/tdds/t.md"
expect_check "W14 undefined ID in a TDD" ".hordev/tdds/t.md:3: ZZ-998 is cited but has no entry in the ledger" 1 "$W" a.md b.md

# A file the ID check could not read may cite anything, so the wave stays shut.
mk_wave
mkdir -p "$W/.hordev/tdds"; printf 'x\n' > "$W/.hordev/tdds/broken.md"; S=$(scratch)
printf '#!/bin/sh\ncase "$*" in *broken.md*) exit 2 ;; esac\nexec "%s" "$@"\n' "$(command -v awk)" > "$S/awk"
chmod +x "$S/awk"
OUT=$(PATH="$S:$PATH" bash "$GATE" open "$W" a.md b.md 2>/dev/null); ST=$?
assert_eq "W14 unreadable artifact: stdout" "$OUT" ".hordev: check-ids.sh could not read every file; run it to see which"
assert_eq "W14 unreadable artifact: status" "$ST" 1
assert_absent "W14 unreadable artifact: no marker" "$D/.active"

# --- W15: two problem classes at once, exact output
mk_wave; prompt e2.md 'src/a.ts' 'one, two'
expect_check "W15 case 1: classes 1 and 2" \
  $'e2.md:6: one path per bullet, with any note after an em dash: one, two\ne2.md:5: a.md and e2.md both own src/a.ts' 1 "$W" a.md e2.md

mk_wave
printf 'TASK: see ZZ-999\n\nOUTPUT:\n- src/j.ts\n' > "$D/j.md"
expect_check "W15 case 2: classes 3 and 4" \
  $'j.md:0: no WORKTREE: line\nj.md:1: ZZ-999 is cited but has no entry in the ledger' 1 "$W" j.md

mk_wave
printf 'TASK: see ZZ-999\n\nOUTPUT:\n- src/a.ts\n- x, y\n' > "$D/k.md"
expect_check "W15 case 3: all four classes" \
  $'k.md:5: one path per bullet, with any note after an em dash: x, y\nk.md:4: a.md and k.md both own src/a.ts\nk.md:0: no WORKTREE: line\nk.md:1: ZZ-999 is cited but has no entry in the ledger' \
  1 "$W" a.md k.md

# --- W16: a failed open leaves no marker, and an old one untouched
mk_wave
printf 'TASK: see ZZ-999\n\nOUTPUT:\n- src/a.ts\n- x, y\n' > "$D/k.md"
run_as s1 open "$W" a.md k.md
assert_eq "W16 failed open: stdout" "$OUT" \
  $'k.md:5: one path per bullet, with any note after an em dash: x, y\nk.md:4: a.md and k.md both own src/a.ts\nk.md:0: no WORKTREE: line\nk.md:1: ZZ-999 is cited but has no entry in the ledger'
assert_eq "W16 failed open: status 1" "$ST" 1
assert_absent "W16 failed open: no marker" "$D/.active"
assert_eq "W16 failed open: folder holds only prompts" "$(LC_ALL=C ls -A "$D")" $'a.md\nb.md\nk.md'

mk_wave
printf 'TASK: see ZZ-999\n\nOUTPUT:\n- src/a.ts\n- x, y\n' > "$D/k.md"
printf 'session old\nprompt zzz.md\n' > "$D/.active"
run_as s1 open "$W" a.md k.md
assert_bytes "W16 failed open: old marker untouched" "$D/.active" $'session old\nprompt zzz.md\n'

# --- W17: prompts as bare names and as paths
mk_wave
w17_check() {   # w17_check <id> <expected stdout>
  assert_eq "$1: stdout" "$OUT" "$2"
  assert_eq "$1: status 0" "$ST" 0
  assert_bytes "$1: marker" "$D/.active" $'session s1\nprompt a.md\n'
  rm -f "$D/.active"
}
run_as s1 open "$W" a.md
w17_check "W17 bare name" "wave open: 1 prompts, 2 surfaces"
run_as s1 open "$W" "$D/a.md"
w17_check "W17 absolute path" "wave open: 1 prompts, 2 surfaces"
run_as s1 open "$W/" "$D/a.md"
w17_check "W17 trailing slash on the worktree" "wave open: 1 prompts, 2 surfaces"
ORIG=$PWD; cd "$W"
run_as s1 open . .hordev/dispatch/a.md
w17_check "W17 relative worktree and path" "wave open: 1 prompts, 2 surfaces"
run_as s1 open . ./.hordev/dispatch/a.md
w17_check "W17 relative path with ./" "wave open: 1 prompts, 2 surfaces"
cd "$ORIG"

# --- W18: a prompt outside the dispatch folder is a problem
mk_wave
W2=$(real_path "$(scratch)")
mkdir -p "$W2/.hordev/dispatch"; cp "$D/a.md" "$W2/.hordev/dispatch/a.md"
mkdir -p "$D/sub"; cp "$D/a.md" "$D/sub/a.md"
cp "$D/a.md" "$W/src/p.md"
expect_check "W18 prompt in src/" "$W/src/p.md:0: prompt is not in .hordev/dispatch/ of this worktree" 1 "$W" "$W/src/p.md"
expect_check "W18 prompt in another worktree" "$W2/.hordev/dispatch/a.md:0: prompt is not in .hordev/dispatch/ of this worktree" 1 "$W" "$W2/.hordev/dispatch/a.md"
expect_check "W18 prompt in a subfolder of dispatch" "$D/sub/a.md:0: prompt is not in .hordev/dispatch/ of this worktree" 1 "$W" "$D/sub/a.md"
expect_check "W18 missing prompt" "nope.md:0: no such prompt file" 1 "$W" nope.md

# --- W19: usage errors exit 2 and print nothing on stdout
usage_row() {   # usage_row <id> <text stderr must contain> <args...>
  local id=$1 want=$2; shift 2
  run_err "$@"
  assert_contains "$id: stderr" "$ERR" "$want"
  assert_eq "$id: status 2" "$ST" 2
  run "$@"
  assert_empty "$id: stdout empty" "$OUT"
}
mk_wave
usage_row "W19 no arguments" "usage: check-dispatch.sh"
usage_row "W19 check without prompts" "usage: check-dispatch.sh" check "$W"
usage_row "W19 open without prompts" "usage: check-dispatch.sh" open "$W"
usage_row "W19 unknown command" "usage: check-dispatch.sh" frob "$W" a.md
usage_row "W19 close without worktree" "usage: check-dispatch.sh" close
usage_row "W19 worktree does not exist" "no such worktree" check "$W/nope" a.md

# --- W20: a symlinked skill directory still finds its siblings
mk_wave
T=$(scratch); mkdir "$T/x"; ln -s "$REPO/skills/dispatching-hordes" "$T/x/dh"
OUT=$(CLAUDE_CODE_SESSION_ID=s1 bash "$T/x/dh/check-dispatch.sh" open "$W" a.md b.md 2>/dev/null); ST=$?; split
assert_eq "W20 symlinked install: stdout" "$OUT" "wave open: 2 prompts, 4 surfaces"
assert_eq "W20 symlinked install: status 0" "$ST" 0
assert_present "W20 symlinked install: marker written" "$D/.active"

# --- W21: a broken install exits 2 and writes no marker
mk_wave
T=$(scratch); mkdir -p "$T/skills/dispatching-hordes"
cp "$REPO/skills/dispatching-hordes/check-dispatch.sh" "$T/skills/dispatching-hordes/"
OUT=$(bash "$T/skills/dispatching-hordes/check-dispatch.sh" open "$W" a.md 2>&1); ST=$?
assert_eq "W21 no hooks/lib.sh: status 2" "$ST" 2
assert_contains "W21 no hooks/lib.sh: message names lib.sh" "$OUT" "lib.sh"
assert_absent "W21 no hooks/lib.sh: no marker" "$D/.active"
mkdir -p "$T/hooks"; cp "$REPO/hooks/lib.sh" "$T/hooks/lib.sh"
OUT=$(bash "$T/skills/dispatching-hordes/check-dispatch.sh" open "$W" a.md 2>&1); ST=$?
assert_eq "W21 no check-ids.sh: status 2" "$ST" 2
assert_contains "W21 no check-ids.sh: message names check-ids.sh" "$OUT" "check-ids.sh"
assert_absent "W21 no check-ids.sh: no marker" "$D/.active"

# --- W22: a blank line inside a block hides nothing from the overlap check
mk_wave
prompt s1.md 'src/one.ts' 'src/shared.ts'
printf 'WORKTREE: %s\nOUTPUT:\n- src/two.ts\n\n- src/shared.ts\n' "$W" > "$D/s2.md"
expect_check "W22 overlap below a blank line" "s2.md:5: s1.md and s2.md both own src/shared.ts" 1 "$W" s1.md s2.md

# --- W22b: the same prompt given twice does not collide with itself
expect_check "W22 a prompt named twice" "wave ok: 2 prompts, 4 surfaces" 0 "$W" s1.md s1.md

# --- W23: a large wave is checked in seconds. Comparing every pair of paths used
# to start a process per pair: 37 s for 20 prompts of 12 files.
mk_wave
i=0; names=""
while [ "$i" -lt 20 ]; do
  i=$((i + 1)); files=""
  for j in 1 2 3 4 5 6 7 8 9 10 11; do files="$files src/m$i/f$j.ts"; done
  # shellcheck disable=SC2086
  prompt "big$i.md" $files "src/g$i/**"
  names="$names big$i.md"
done
prompt last.md 'src/m7/f3.ts' 'src/g9/deep/x.ts'
# shellcheck disable=SC2086
cheap "W23 21 prompts, 242 paths: at most 10 s of CPU time" 10 run check "$W" $names last.md
assert_eq "W23 both overlaps in a 21-prompt wave are found" "$OUT" \
  $'last.md:5: big7.md and last.md both own src/m7/f3.ts\nlast.md:6: big9.md and last.md both own src/g9/deep/x.ts'

# --- W24: an ID that is not a ledger's. Nothing else says how to get past it.
mk_wave
printf 'TASK: PROJ-1234\nWORKTREE: %s\nOUTPUT:\n- src/t.ts\n' "$W" > "$D/t.md"
run_err check "$W" t.md
assert_contains "W24 a ticket ID: stderr names the variable that skips it" "$ERR" 'HORDEV_ID_IGNORE="PROJ"'
OUT=$(env -u CLAUDE_CODE_SESSION_ID HORDEV_ID_IGNORE=PROJ bash "$GATE" check "$W" t.md 2>/dev/null); ST=$?
assert_eq "W24 and with it set the wave passes" "$ST" 0

# --- W25: the gate prints what it read. Two prompts once owned one file and the wave
# opened, because a bullet under a label inside the block was not read as a surface.
mk_wave
{ printf 'WORKTREE: %s\n\nOUTPUT:\n- src/widget.ts\n- admin/**\n\n**Tests**\n- test/widget.test.ts\n- admin/x.ts\n' "$W"
  printf '\nREAD FIRST\n- docs/a.md — the brief\n- test/widget.test.ts again\n'; } > "$D/w.md"
run_as s1 open "$W" w.md b.md
assert_eq "W25 open: first line" "$OUT" "wave open: 2 prompts, 4 surfaces"
assert_eq "W25 open: what each prompt may write, and what it names but may not" "$LIST" \
"  w.md may write src/widget.ts, admin/**
    not test/widget.test.ts (line 8), docs/a.md (line 12): named outside OUTPUT
  b.md may write src/b.ts, test/b.test.ts"
run check "$W" w.md b.md
assert_contains "W25 check prints the same" "$LIST" "not test/widget.test.ts (line 8)"
mk_wave
run check "$W" a.md b.md
assert_not_contains "W25 nothing named elsewhere: no such line" "$LIST" "named outside OUTPUT"

finish
