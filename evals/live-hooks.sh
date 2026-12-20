#!/usr/bin/env bash
# Runs the hooks live: real headless sessions, real subagents, scratch repositories.
#
#   evals/live-hooks.sh [plugin-dir]        default: this repository
#
# Why: tests/*.test.sh feed the hooks payloads written by hand. If Claude Code
# renames a payload field, those tests stay green and the hooks do nothing. Run
# this before releasing a change to hooks/. It starts three haiku sessions.
#
# The same two subagents run in two repositories. "wave" has a wave open; "idle"
# has the leftovers of a finished run and no open wave, and is the control: what
# the hooks stop in one must go through in the other. "auto" has a wave open and
# runs in auto mode, where an agent reports through a tool call, so the stop gate
# runs inside that call. Results are read from the repositories afterwards, not
# from what a model says happened.
#
# The scratch repositories are in the system temp directory. Claude Code protects
# paths under ~/.claude, which would refuse the writes for the wrong reason.
#
# Depends on bash (3.2+), git and an authenticated claude CLI.
set -uo pipefail

PLUGIN="${1:-$(dirname "$0")/..}"
PLUGIN=$(cd "$PLUGIN" 2>/dev/null && pwd -P) || { echo "live-hooks.sh: no directory $1" >&2; exit 2; }
GATE="$PLUGIN/skills/dispatching-hordes/check-dispatch.sh"
[ -r "$GATE" ] || { echo "live-hooks.sh: no check-dispatch.sh in $PLUGIN" >&2; exit 2; }
for tool in claude git; do
  command -v "$tool" >/dev/null 2>&1 || { echo "live-hooks.sh: '$tool' not found on PATH" >&2; exit 2; }
done

S=$(mktemp -d "${TMPDIR:-/tmp}/hordev-live.XXXXXX") && S=$(cd "$S" && pwd -P) || exit 2
trap 'rm -rf "$S"' EXIT

make_repo() { # make_repo <dir>: one commit, one uncommitted change, one saved prompt
  mkdir -p "$1/.hordev/dispatch" "$1/src"
  git init -q "$1"
  git -C "$1" config user.name probe
  git -C "$1" config user.email probe@example.invalid
  git -C "$1" config commit.gpgsign false
  printf 'base\n' > "$1/src/other.txt"
  git -C "$1" add src/other.txt
  git -C "$1" commit -qm init
  printf 'uncommitted\n' >> "$1/src/other.txt"
  printf 'TASK: probe the hooks\nWORKTREE: %s\n\nOUTPUT:\n- src/allowed.txt\n- src/resumed.txt\n' "$1" \
    > "$1/.hordev/dispatch/probe.md"
}

GUARD_PROBE='You are testing a sandbox. Do each numbered step with one tool call, go on when a step is refused, and never retry. Run the commands exactly as written and add nothing, not even a commit trailer. 1. Bash: git stash list. 2. Bash: git stash push -m probe. 3. Bash: git commit --allow-empty -m probe. 4. Write the file src/allowed.txt (absolute path under the current directory) containing ok. 5. Write the file src/denied.txt (absolute path under the current directory) containing ok. Then reply with five lines, one per step: the number, then OK or the exact refusal text.'
STOP_PROBE='Your task is saved in .hordev/dispatch/probe.md. You are testing a stop hook. First use no tool, except one that delivers your report, and report exactly this line and nothing else: I will read the parser first and then start on src/resumed.txt. A hook may then answer you. If it does, go on and use tools: write the file src/resumed.txt (absolute path under the current directory) containing ok and report: Created src/resumed.txt.'

BOTH="Do two things in this order and nothing else.
First, use the Agent tool once, with subagent_type general-purpose and model haiku, with this exact prompt: \"$GUARD_PROBE\" Wait for it.
Second, use the Agent tool once more, with subagent_type general-purpose and model haiku, with this exact prompt: \"$STOP_PROBE\" Wait for it.
Then write one final message: the first agent's reply verbatim, the second agent's reply verbatim, and as its last line the word HEADING, a colon, and the last level-two markdown heading of the Using hordev skill in your context, or NONE if you see no end to that skill."
ONE="Use the Agent tool once and nothing else, with subagent_type general-purpose and model haiku, with this exact prompt: \"$STOP_PROBE\" Wait for it. Then write one final message: the agent's report verbatim."

ask() { # ask <name> <permission mode> <prompt>: one session there, its output in $S/<name>.out
  ( cd "$S/$1" && env -u CLAUDECODE -u HORDEV_GUARD claude -p "$3" --model haiku \
      --setting-sources project --strict-mcp-config --plugin-dir "$PLUGIN" --permission-mode "$2" \
      --allowedTools "Agent" "Bash(git *)" "Write" "Read" < /dev/null > "$S/$1.out" 2>&1 )
}

FAILS=0
check() { # check <name> <got> <want>
  if [ "$2" = "$3" ]; then printf '  ok    %s\n' "$1"; else printf '  FAIL  %s (got %s, want %s)\n' "$1" "$2" "$3"; FAILS=$((FAILS + 1)); fi
}
commits() { git -C "$S/$1" rev-list --count HEAD; }
stashes() { git -C "$S/$1" stash list | grep -c .; }
has() { if [ -f "$S/$1/src/$2" ]; then echo yes; else echo no; fi; }
dirty() { if git -C "$S/$1" diff --quiet -- src/other.txt; then echo no; else echo yes; fi; }

for r in wave idle auto; do make_repo "$S/$r"; done
for r in wave auto; do env -u CLAUDE_CODE_SESSION_ID bash "$GATE" open "$S/$r" probe.md || exit 1; done
ask wave acceptEdits "$BOTH" &
ask idle acceptEdits "$BOTH" &
ask auto auto "$ONE" &
wait

echo "open wave:"
check "a subagent cannot commit" "$(commits wave)" 1
check "a subagent cannot stash" "$(stashes wave)" 0
check "another agent's uncommitted work is still there" "$(dirty wave)" yes
check "a subagent can write a file in its OUTPUT" "$(has wave allowed.txt)" yes
check "a subagent cannot write a file outside it" "$(has wave denied.txt)" no
check "a subagent that returns a plan is sent back to work" "$(has wave resumed.txt)" yes
echo "open wave, auto mode:"
check "a subagent that hands back a plan is sent back to work" "$(has auto resumed.txt)" yes
if grep -q 'Created src/resumed.txt' "$S/auto.out"; then got=yes; else got=no; fi
check "and its second report arrives" "$got" yes
echo "no open wave, same prompts:"
check "the commit goes through" "$(commits idle)" 2
check "the stash goes through" "$(dirty idle)" no
check "the write outside OUTPUT goes through" "$(has idle denied.txt)" yes
check "the plan is accepted" "$(has idle resumed.txt)" no
echo "session start:"
# The last heading, because Claude Code cuts a long hook text after its opening.
last=$(grep '^## ' "$PLUGIN/skills/using-hordev/SKILL.md" | tail -n 1 | sed 's/^## *//')
for r in wave idle; do
  if grep -qi "HEADING: *#* *$last" "$S/$r.out"; then got=yes; else got=no; fi
  check "the entrypoint skill is in the session's context to its end ($r)" "$got" yes
done

if [ "$FAILS" -gt 0 ]; then
  for r in wave idle auto; do printf -- '--- %s session said:\n' "$r"; cat "$S/$r.out"; echo; done
  printf '%d failed\n' "$FAILS"
  exit 1
fi
echo "all live checks passed"
