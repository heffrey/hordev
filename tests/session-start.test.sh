#!/usr/bin/env bash
# hooks/session-start.sh: the JSON decodes to the skill's exact text, fast.
set -uo pipefail
. "$(dirname "$0")/lib.sh"

HOOK="${HOOK:-$REPO/hooks/session-start.sh}"
PRE='{"hookSpecificOutput":{"hookEventName":"SessionStart","additionalContext":"'
POST='"}}'
D=$(scratch)

mkroot() {  # mkroot <name> <printf format>: $D/<name>/skills/using-hordev/SKILL.md holds the formatted bytes
  mkdir -p "$D/$1/skills/using-hordev"
  printf "$2" > "$D/$1/skills/using-hordev/SKILL.md"
}
run_hook() {  # run_hook <root>: stdout in $D/stdout and $out, status in $st, stderr in $err
  CLAUDE_PLUGIN_ROOT=$1 /bin/bash "$HOOK" > "$D/stdout" 2> "$D/stderr" < /dev/null; st=$?
  out=$(cat "$D/stdout"); err=$(cat "$D/stderr")
}

# Bash-only JSON string decoder: left to right, one escape at a time. Returns 1 on a
# bare quote, a bare backslash, or an escape other than \\ \" \n \r \t.
decode_context() {  # decode_context <hook stdout> <outfile>
  local LC_ALL=C s=$1 acc= run
  case "$s" in "$PRE"*"$POST") ;; *) return 1 ;; esac
  s=${s#"$PRE"}; s=${s%"$POST"}
  while [ -n "$s" ]; do
    case "$s" in
      '\\'*) acc="$acc\\"; s=${s#??} ;;
      '\"'*) acc="$acc\""; s=${s#??} ;;
      '\n'*) acc="$acc"$'\n'; s=${s#??} ;;
      '\r'*) acc="$acc"$'\r'; s=${s#??} ;;
      '\t'*) acc="$acc"$'\t'; s=${s#??} ;;
      '\'*) return 1 ;;
      '"'*) return 1 ;;
      *) run=${s%%[\\\"]*}; acc="$acc$run"; s=${s#"$run"} ;;
    esac
  done
  printf '%s' "$acc" > "$2"
}

# One timed attempt: 0 if the hook exits inside <seconds>. Kills it otherwise.
within() {  # within <seconds> <root>
  local n=$1 i=0 pid
  CLAUDE_PLUGIN_ROOT=$2 /bin/bash "$HOOK" > "$D/timed" 2>/dev/null < /dev/null &
  pid=$!
  while [ "$i" -lt "$n" ]; do
    sleep 1; i=$((i + 1))
    kill -0 "$pid" 2>/dev/null || break
  done
  if kill -0 "$pid" 2>/dev/null; then kill "$pid" 2>/dev/null; wait "$pid" 2>/dev/null; return 1; fi
  wait "$pid"
}
within_any() { local a; for a in 1 2 3; do within "$@" && return 0; done; return 1; }   # one clean attempt of three passes

# Unit 1: exact output and exact round trip, one fixture per row.
# row <name> <printf format of the skill file> <expected JSON string body, as it appears in stdout>
row() {
  mkroot "$1" "$2"; run_hook "$D/$1"
  printf '%s%s%s\n' "$PRE" "$3" "$POST" > "$D/expected"
  cmp -s "$D/expected" "$D/stdout" && pass "$1: stdout is exactly the envelope" || fail "$1: stdout is exactly the envelope" "got: $out"
  if decode_context "$out" "$D/decoded" && cmp -s "$D/decoded" "$D/$1/skills/using-hordev/SKILL.md"; then
    pass "$1: decodes to the file, byte for byte"
  else
    fail "$1: decodes to the file, byte for byte"
  fi
  assert_status "$1: exit 0" "$st" 0
  assert_status "$1: one line of output" "$(( $(wc -l < "$D/stdout") ))" 1
}
row plain       'one\ntwo\n'                    'one\ntwo\n'
row backslash   'a\\b\\\\c\\n\n'                'a\\b\\\\c\\n\n'
row quotes      'say "hi" \\"x\\"\n'            'say \"hi\" \\\"x\\\"\n'
row tab         'a\tb\n'                        'a\tb\n'
row crlf        'a\r\nb\r\n'                    'a\r\nb\r\n'
row no-final-nl 'first\nlast'                   'first\nlast'
row empty-lines '\n\nx\n\n\n'                   '\n\nx\n\n\n'
row mid-empty   'a\n\nb\n'                      'a\n\nb\n'
row empty-file  ''                              ''
row non-ascii   'caf\303\251 \342\200\224 \346\227\245 \360\237\230\200\n' "$(printf 'caf\303\251 \342\200\224 \346\227\245 \360\237\230\200')"'\n'

# Unit 2: the decoder can fail.
for bad in 'a"b' 'a\b' 'a\u0041' 'a\/b'; do
  decode_context "$PRE$bad$POST" "$D/x" && fail "decoder rejects: $bad" || pass "decoder rejects: $bad"
done
decode_context "${PRE}x\\\\ny$POST" "$D/x"
[ "$(cat "$D/x")" = 'x\ny' ] && pass "decoder turns \\\\n into backslash then n, not a newline" || fail "decoder turns \\\\n into backslash then n, not a newline"

# Unit 3: a missing entrypoint is silent.
mkdir -p "$D/bare"; run_hook "$D/bare"
assert_status "missing skill: exit 0" "$st" 0
assert_empty "missing skill: no stdout" "$out"
assert_empty "missing skill: no stderr" "$err"
run_hook "$D/no-such-dir"
assert_status "missing root: exit 0" "$st" 0
assert_empty "missing root: no stdout" "$out"

# Unit 4: the real entrypoint, any locale.
real="$REPO/skills/using-hordev/SKILL.md"
for loc in C en_US.UTF-8; do
  LC_ALL=$loc run_hook "$REPO"
  decode_context "$out" "$D/decoded" && cmp -s "$D/decoded" "$real" && pass "real skill, LC_ALL=$loc: byte-equal" || fail "real skill, LC_ALL=$loc: byte-equal"
  case "$out" in *$'\t'*|*$'\r'*|*$'\n'*) fail "real skill, LC_ALL=$loc: no raw control character" ;; *) pass "real skill, LC_ALL=$loc: no raw control character" ;; esac
done
( unset CLAUDE_PLUGIN_ROOT; /bin/bash "$HOOK" < /dev/null > "$D/unset" 2>/dev/null )
cmp -s "$D/unset" "$D/stdout" && pass "no CLAUDE_PLUGIN_ROOT: finds the skill beside the script" || fail "no CLAUDE_PLUGIN_ROOT: finds the skill beside the script"

# Claude Code caps a hook's context at 10,000 characters. Past that the model gets
# the first 2,000 and a file path, which is how every 0.8.5 session began. Bytes are
# counted: never fewer than characters, and the same in every locale.
size=$(decode_context "$(CLAUDE_PLUGIN_ROOT="$REPO" /bin/bash "$HOOK" < /dev/null)" "$D/decoded" && wc -c < "$D/decoded" | tr -d ' ')
[ "${size:-0}" -gt 2000 ] && [ "$size" -le 10000 ] && pass "real skill: fits a hook's 10,000 characters" \
  || fail "real skill: fits a hook's 10,000 characters" "${size:-none} bytes"

# Unit 5: time. Real skill under 1 s; the same text x10 under 3 s (today's loop is quadratic: minutes).
within_any 1 "$REPO" && pass "real skill: finishes within 1 s" || fail "real skill: finishes within 1 s"
mkdir -p "$D/big/skills/using-hordev"
for i in 1 2 3 4 5 6 7 8 9 10; do cat "$real"; done > "$D/big/skills/using-hordev/SKILL.md"
within_any 3 "$D/big" && pass "skill x10: finishes within 3 s" || fail "skill x10: finishes within 3 s"
out=$(cat "$D/timed")
case "$out" in "$PRE"*"$POST") pass "skill x10: complete envelope" ;; *) fail "skill x10: complete envelope" ;; esac

rm -rf "$D"
finish
