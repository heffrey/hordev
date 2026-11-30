#!/usr/bin/env bash
# Shared paths for hooks and skill helpers. Source this file; do not execute it.
HORDEV_ROOT="${HORDEV_ROOT:-${PLUGIN_ROOT:-${CLAUDE_PLUGIN_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}}}"
HORDEV_RUNTIME="${HORDEV_RUNTIME:-claude}"
if [ -z "${HORDEV_HOME:-}" ]; then
  case "$HORDEV_RUNTIME" in
    codex) HORDEV_HOME="${CODEX_HOME:-${HOME:+$HOME/.codex}}"; HORDEV_HOME="${HORDEV_HOME:+$HORDEV_HOME/hordev}" ;;
    *) HORDEV_HOME="${HOME:+$HOME/.claude/hordev}" ;;
  esac
fi
export HORDEV_ROOT HORDEV_RUNTIME HORDEV_HOME

# Git knows about worktrees outside the checkout and those created by any agent.
# Parse NUL-delimited porcelain so spaces and quoted characters stay literal.
hordev_worktrees() {
  local record
  while IFS= read -r -d '' record; do
    case "$record" in worktree\ *) printf '%s\n' "${record#worktree }" ;; esac
  done < <(git -C "$1" worktree list --porcelain -z 2>/dev/null)
}

# All registered worktrees of one repository count as one project. Fixture or
# non-Git projects retain the legacy path convention.
hordev_project_key() {
  local path=$1 common
  common=$(git -C "$path" rev-parse --git-common-dir 2>/dev/null) || common=""
  if [ -n "$common" ]; then
    case "$common" in /*) ;; *) common="$path/$common" ;; esac
    (cd "$common" 2>/dev/null && pwd -P) && return
  fi
  path="${path%%/.claude/worktrees/*}"
  printf '%s\n' "${path%%/.hordev/worktrees/*}"
}
