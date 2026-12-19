#!/usr/bin/env bash
# Deterministic guard for hordev subagents (PreToolUse).
#
# Prose prohibitions in dispatching-hordes failed repeatedly on three mechanical
# boundaries: subagents running mutating git commands (corrupting the shared
# index and stash list), calling EnterWorktree (moving the session isolation pin
# for every sibling), and editing files outside their declared write surface.
#
# Runs only inside subagents (when Claude Code populates agent_id in stdin JSON)
# and only when a hordev run is active (.hordev/ exists or HORDEV_GUARD=on).
# Main-session orchestrator calls exit 0 immediately. HORDEV_GUARD=off disables.
#
# Depends on bash (3.2+) and POSIX tools only (awk, sed, grep, find).
set -uo pipefail

[ "${HORDEV_GUARD:-auto}" = "off" ] && exit 0

input=$(cat 2>/dev/null || true)
[ -n "$input" ] || exit 0

json_escape() {
  local s=$1
  s=${s//\\/\\\\}
  s=${s//\"/\\\"}
  s=${s//$'\t'/\\t}
  s=${s//$'\r'/\\r}
  s=${s//$'\n'/\\n}
  printf '%s' "$s"
}

deny() {
  printf '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":"%s"}}\n' \
    "$(json_escape "$1")"
  exit 0
}

# Extract top-level JSON string field (Bash 3.2 + BSD/GNU awk compatible).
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

# Extract a string field from inside tool_input.
tool_input_field() {
  awk -v key="$1" '
    { buf = (NR == 1 ? $0 : buf "\n" $0) }
    END {
      idx = index(buf, "\"tool_input\"")
      if (idx == 0) exit 0
      sub_s = substr(buf, idx)
      pat = "\"" key "\"[[:space:]]*:[[:space:]]*\""
      if (!match(sub_s, pat)) exit 0
      rest = substr(sub_s, RSTART + RLENGTH)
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

# Only guard subagents; the orchestrator (no agent_id) owns git and worktrees.
agent_id=$(json_field agent_id)
[ -n "$agent_id" ] || exit 0

cwd=$(json_field cwd)
[ -n "$cwd" ] || cwd="${CLAUDE_PROJECT_DIR:-$PWD}"
cwd="${cwd%/}"

ROOT="${cwd%%/.claude/worktrees/*}"
WORK_DIR="$ROOT"
IN_WORKTREE=""
case "$cwd" in
  *"/.claude/worktrees/"*)
    IN_WORKTREE=1
    wt_tail="${cwd#"$ROOT"/.claude/worktrees/}"
    wt_name="${wt_tail%%/*}"
    WORK_DIR="$ROOT/.claude/worktrees/$wt_name"
    ;;
esac

# Stay silent outside hordev projects unless explicitly forced on.
if [ "${HORDEV_GUARD:-auto}" != "on" ]; then
  if [ ! -d "$WORK_DIR/.hordev" ] && [ ! -d "$ROOT/.hordev" ] && [ -z "$IN_WORKTREE" ]; then
    exit 0
  fi
fi

tool_name=$(json_field tool_name)
[ -n "$tool_name" ] || exit 0

# 1. EnterWorktree is never allowed inside a subagent.
if [ "$tool_name" = "EnterWorktree" ]; then
  deny "hordev: subagents may not call EnterWorktree — it moves the session isolation pin for every sibling. Work at the absolute WORKTREE path in your prompt."
fi

# 2. Bash: block mutating git commands (read-only git inspection is allowed so
#    fresh-context horde-qa and Reflect subagents can inspect history and diffs).
find_mutating_git() {
  awk '
    { buf = (NR == 1 ? $0 : buf "\n" $0) }
    END {
      # Split shell command into rough command segments on ;, &&, ||, |, and newlines.
      # Replace quoted strings with placeholder token Q so echo "git commit" is
      # ignored while positional args like `git -C "/path" reset` keep their slot.
      s = buf
      out = ""; in_sq = 0; in_dq = 0; esc = 0
      for (i = 1; i <= length(s); i++) {
        c = substr(s, i, 1)
        if (esc) { esc = 0; continue }
        if (c == "\\" && !in_sq) { esc = 1; continue }
        if (c == "\047" && !in_dq) {
          if (in_sq) { in_sq = 0; out = out "Q" } else { in_sq = 1 }
          continue
        }
        if (c == "\"" && !in_sq) {
          if (in_dq) { in_dq = 0; out = out "Q" } else { in_dq = 1 }
          continue
        }
        if (in_sq || in_dq) continue
        out = out c
      }
      gsub(/&&|\|\||[;|\n]/, "\n", out)
      n = split(out, segs, "\n")
      for (k = 1; k <= n; k++) {
        seg = segs[k]
        sub(/^[[:space:]()]+/, "", seg)
        m = split(seg, w, /[[:space:]]+/)
        idx = 1
        # Skip leading env assignments and harmless wrappers.
        while (idx <= m) {
          if (w[idx] ~ /^[A-Za-z_][A-Za-z0-9_]*=/) { idx++; continue }
          if (w[idx] == "env" || w[idx] == "command" || w[idx] == "time") { idx++; continue }
          if ((w[idx] == "timeout" || w[idx] == "gtimeout") && idx + 1 <= m) {
            idx += 2
            while (idx <= m && w[idx] ~ /^-/) idx++
            continue
          }
          break
        }
        if (idx > m) continue
        cmd = w[idx]
        sub(/^.*\//, "", cmd)
        if (cmd != "git") continue
        idx++
        # Skip git global options before the subcommand.
        while (idx <= m && w[idx] ~ /^-/) {
          opt = w[idx]
          if (opt == "-C" || opt == "-c" || opt == "--git-dir" || opt == "--work-tree" || opt == "--namespace") {
            idx += 2
          } else {
            idx++
          }
        }
        if (idx > m) continue
        subcmd = w[idx]
        if (subcmd ~ /^(add|commit|stash|push|pull|fetch|reset|checkout|switch|restore|rebase|merge|cherry-pick|rm|mv|clean|tag|worktree|am|apply|bisect|gc|prune|revert|submodule)$/) {
          print subcmd
          exit 0
        }
        if (subcmd == "branch") {
          for (j = idx + 1; j <= m; j++) {
            if (w[j] ~ /^(-[dDmMcC]|--delete|--move|--copy)$/) {
              print "branch " w[j]
              exit 0
            }
          }
        }
      }
    }
  '
}

if [ "$tool_name" = "Bash" ]; then
  cmd=$(tool_input_field command)
  [ -n "$cmd" ] || exit 0
  bad_git=$(printf '%s' "$cmd" | find_mutating_git)
  if [ -n "$bad_git" ]; then
    deny "hordev: subagents may not run mutating git commands (git $bad_git). Agents write files only; the orchestrator commits. Compare against BASELINE with diff -ru instead of git stash or git checkout."
  fi
  exit 0
fi

# 3. Edit / Write / NotebookEdit: block main-checkout escapes and writes outside
#    declared OUTPUT surfaces in .hordev/dispatch/*.md.
case "$tool_name" in
  Edit|Write|NotebookEdit) ;;
  *) exit 0 ;;
esac

target=$(tool_input_field file_path)
[ -n "$target" ] || target=$(tool_input_field notebook_path)
[ -n "$target" ] || exit 0

# Normalize target path to an absolute path without /./ or trailing /.
normalize_path() {
  local p="$1"
  case "$p" in
    /*) ;;
    *) p="$cwd/$p" ;;
  esac
  awk -v p="$p" '
    BEGIN {
      n = split(p, parts, "/")
      depth = 0
      for (i = 1; i <= n; i++) {
        seg = parts[i]
        if (seg == "" || seg == ".") continue
        if (seg == "..") { if (depth > 0) depth--; continue }
        stack[++depth] = seg
      }
      out = ""
      for (i = 1; i <= depth; i++) out = out "/" stack[i]
      if (out == "") out = "/"
      print out
    }
  '
}

abs_target=$(normalize_path "$target")
abs_root=$(normalize_path "$ROOT")
abs_work=$(normalize_path "$WORK_DIR")

# Always allow user-level hordev home (Reflect proposals) and .hordev/ artifacts
# (specs, TDDs, assumptions, run logs).
hordev_home="${HORDEV_HOME:-${HOME:+$HOME/.claude/hordev}}"
if [ -n "$hordev_home" ]; then
  abs_home=$(normalize_path "$hordev_home")
  case "$abs_target" in
    "$abs_home" | "$abs_home"/*) exit 0 ;;
  esac
fi

case "$abs_target" in
  "$abs_work/.hordev" | "$abs_work/.hordev"/*) exit 0 ;;
  "$abs_root/.hordev" | "$abs_root/.hordev"/*) exit 0 ;;
esac

# Allow scratch writes outside the project root (e.g., /tmp or $TMPDIR).
case "$abs_target" in
  "$abs_root"/* | "$abs_work"/*) ;;
  *)
    case "$abs_target" in
      /tmp/* | /var/tmp/* | /private/tmp/*) exit 0 ;;
    esac
    if [ -n "${TMPDIR:-}" ]; then
      abs_tmp=$(normalize_path "$TMPDIR")
      case "$abs_target" in
        "$abs_tmp"/*) exit 0 ;;
      esac
    fi
    ;;
esac

# Block writes to the main checkout when running inside a horde worktree.
if [ -n "$IN_WORKTREE" ]; then
  case "$abs_target" in
    "$abs_work"/*) ;;
    "$abs_root"/*)
      deny "hordev: refusing subagent write to main checkout ($abs_target) while isolated in worktree $abs_work."
      ;;
  esac
fi

# Enforce declared OUTPUT surfaces when saved dispatch prompts exist.
dispatch_dir="$abs_work/.hordev/dispatch"
[ -d "$dispatch_dir" ] || exit 0

extract_surfaces() {
  local f
  for f in "$dispatch_dir"/*.md; do
    [ -r "$f" ] || continue
    awk '
      /^OUTPUT([[:space:]:]|—|--|$)/ { in_out = 1; next }
      in_out && /^[A-Z][A-Z0-9 _-]+:/ { in_out = 0; next }
      in_out && /^[[:space:]]*$/ { in_out = 0; next }
      in_out && /^[[:space:]]*[-*][[:space:]]+/ {
        line = $0
        sub(/^[[:space:]]*[-*][[:space:]]+/, "", line)
        sub(/[[:space:]]+(—|--|#|\().*$/, "", line)
        gsub(/`/, "", line)
        sub(/^[[:space:]]+/, "", line)
        sub(/[[:space:]]+$/, "", line)
        sub(/^\.\//, "", line)
        if (line != "") print line
      }
    ' "$f"
  done
}

surfaces=$(extract_surfaces)
[ -n "$surfaces" ] || exit 0

case "$abs_target" in
  "$abs_work"/*) rel_target="${abs_target#"$abs_work"/}" ;;
  *) exit 0 ;;
esac

# Check rel_target against declared OUTPUT patterns (exact, dir prefix, * / ** globs).
matched=$(awk -v target="$rel_target" '
  function glob_to_re(g,    re, i, c) {
    re = "^"
    for (i = 1; i <= length(g); i++) {
      c = substr(g, i, 1)
      if (c == "*") {
        if (substr(g, i + 1, 1) == "*") {
          re = re ".*"
          i++
        } else {
          re = re "[^/]*"
        }
      } else if (c == "?") {
        re = re "[^/]"
      } else if (index(".+()[]{}^$|\\", c) > 0) {
        re = re "\\" c
      } else {
        re = re c
      }
    }
    return re "$"
  }
  {
    pat = $0
    if (pat == target) { print "yes"; exit 0 }
    if (substr(pat, length(pat), 1) == "/" && index(target, pat) == 1) { print "yes"; exit 0 }
    if (target ~ glob_to_re(pat)) { print "yes"; exit 0 }
  }
' <<< "$surfaces")

if [ "$matched" != "yes" ]; then
  deny "hordev: $rel_target is outside the declared OUTPUT write surface in .hordev/dispatch/. Stop and list it under NEEDS FROM ORCHESTRATOR instead of editing it."
fi

exit 0
