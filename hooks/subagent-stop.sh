#!/usr/bin/env bash
# Deterministic worker output gate for hordev subagents (SubagentStop).
#
# Catches two repeat failure modes before control returns to the orchestrator:
#   1. Returning a plan instead of code ("Here is the plan", "Would you like me
#      to implement") during an active dispatch wave.
#   2. Leaving stub markers (NotImplementedError, FIXME, # stub, // stub,
#      TODO: implement, throw ... not implemented) in files this agent reports
#      touching. Scanning only paths named in the agent's own message keeps the
#      check concurrency-safe when sibling agents share a worktree.
#
# Respects stop_hook_active so a subagent is never trapped in a loop, ignores
# honestly BLOCKED agents, QA verifiers, and Reflect agents, and stays silent
# outside active dispatch waves. HORDEV_GUARD=off disables.
#
# Depends on bash (3.2+) and POSIX tools only (awk, grep, sed).
set -uo pipefail

[ "${HORDEV_GUARD:-auto}" = "off" ] && exit 0

input=$(cat 2>/dev/null || true)
[ -n "$input" ] || exit 0

# Never loop a subagent that is already continuing from a SubagentStop block.
case "$input" in
  *'"stop_hook_active":true'* | *'"stop_hook_active": true'*) exit 0 ;;
esac

json_escape() {
  local s=$1
  s=${s//\\/\\\\}
  s=${s//\"/\\\"}
  s=${s//$'\t'/\\t}
  s=${s//$'\r'/\\r}
  s=${s//$'\n'/\\n}
  printf '%s' "$s"
}

block() {
  printf '{"decision":"block","reason":"%s"}\n' "$(json_escape "$1")"
  exit 0
}

json_field() {
  awk -v key="$1" '
    { buf = (NR == 1 ? $0 : buf "\n" $0) }
    END {
      pat = "\"" key "\"[[:space:]]*:[[:space:]]*\""
      if (!match(buf, pat)) exit 0
      rest = substr(buf, RSTART + RLENGTH)
      out = ""; esc = 0
      for (i = 1; i <= length(rest); i++) {
        c = substr(rest, i, 1)
        if (esc) {
          if (c == "n") out = out "\n"
          else if (c == "t") out = out "\t"
          else if (c == "r") out = out "\r"
          else out = out c
          esc = 0
        } else if (c == "\\") {
          esc = 1
        } else if (c == "\"") {
          printf "%s", out
          exit 0
        } else {
          out = out c
        }
      }
    }
  ' <<< "$input"
}

cwd=$(json_field cwd)
[ -n "$cwd" ] || cwd="${CLAUDE_PROJECT_DIR:-$PWD}"
cwd="${cwd%/}"

ROOT="${cwd%%/.claude/worktrees/*}"
WORK_DIR="$ROOT"
case "$cwd" in
  *"/.claude/worktrees/"*)
    wt_tail="${cwd#"$ROOT"/.claude/worktrees/}"
    wt_name="${wt_tail%%/*}"
    WORK_DIR="$ROOT/.claude/worktrees/$wt_name"
    ;;
esac

# Only gate implementation waves that actually have saved dispatch prompts.
has_dispatch=""
for f in "$WORK_DIR/.hordev/dispatch"/*.md; do
  [ -r "$f" ] && { has_dispatch=1; break; }
done
[ -n "$has_dispatch" ] || exit 0

msg=$(json_field last_assistant_message)
[ -n "$msg" ] || exit 0

# Never block an honestly BLOCKED worker, a QA verifier report, or Reflect.
if printf '%s' "$msg" | grep -qE '(^|[^A-Za-z])BLOCKED([^A-Za-z]|$)|proposed-amendments\.md|Result:[[:space:]]*(PASS|FAIL)|nothing repeated|no amendment'; then
  exit 0
fi

# 1. Catch plan-instead-of-code responses.
if printf '%s' "$msg" | grep -qiE '(here is (the|a|my) (implementation )?plan|would you like me to (implement|proceed|apply)|shall i (proceed|implement)|ready for (your )?(approval|sign-?off)|^#+[[:space:]]*(implementation )?plan[[:space:]]*$)'; then
  block "hordev: you returned a plan or asked for approval instead of implementing the code. Implement the files in OUTPUT directly, run the exact verification command, and paste the raw output (or report BLOCKED)."
fi

# 2. Scan files this agent mentioned in its report for unfinished stub markers.
#    Ignore markdown/docs and files outside WORK_DIR.
mentioned_paths=$(awk '
  {
    line = $0
    while (match(line, /[A-Za-z0-9_.\/-]+\.[A-Za-z0-9]+/)) {
      tok = substr(line, RSTART, RLENGTH)
      sub(/^\.\//, "", tok)
      if (tok !~ /\.md$/ && tok !~ /^\.hordev\// && index(tok, "/") > 0) print tok
      line = substr(line, RSTART + RLENGTH)
    }
  }
' <<< "$msg" | sort -u)

stubs=""
if [ -n "$mentioned_paths" ]; then
  while IFS= read -r rel; do
    [ -n "$rel" ] || continue
    case "$rel" in
      /*) path="$rel" ;;
      *) path="$WORK_DIR/$rel" ;;
    esac
    [ -r "$path" ] || continue
    hit=$(grep -nE 'NotImplementedError|FIXME|TODO:[[:space:]]*(implement|fill|finish)|(#|//)[[:space:]]*stub([^A-Za-z]|$)|throw new Error\([^)]*[Nn]ot [Ii]mplemented' "$path" 2>/dev/null | head -n 3)
    if [ -n "$hit" ]; then
      while IFS= read -r h; do
        [ -n "$h" ] || continue
        stubs="${stubs}${stubs:+; }${rel}:${h}"
      done <<< "$hit"
    fi
  done <<< "$mentioned_paths"
fi

if [ -n "$stubs" ]; then
  block "hordev: unfinished stub markers found in your output ($stubs). Finish the implementation and re-run the verification command before stopping, or report BLOCKED with the reason."
fi

exit 0
