#!/usr/bin/env bash
# Shared skills must not depend on a specific agent runtime. Adapters own those
# mechanics. An optional repository root allows fixture and downstream checks.
set -euo pipefail
root="${1:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
[ -d "$root/skills" ] || { echo "check-portability: no skills directory at $root" >&2; exit 2; }
pattern='(^|[^[:alnum:]_])([Hh]aiku|[Ss]onnet|[Oo]pus)([^[:alnum:]_]|$)|EnterWorktree|TodoWrite|TaskOutput|TaskStop|TeamCreate|SendMessage|collaboration[.]spawn_agent|functions[.]exec|Skill tool|Bash tool|Task tool|Agent[[:space:]]*\(|Skill[[:space:]]*\(|CLAUDE_[A-Z_]+|[.](claude|codex)/|cannot see (this|the) conversation|no context left|a single wave of 50|\{\{[^}]*\|\|'
status=0
while IFS= read -r -d '' file; do
  if grep -En "$pattern" "$file"; then
    printf 'check-portability: runtime-specific instruction in %s; move mechanics to adapters/\n' "$file" >&2
    status=1
  fi
done < <(find "$root/skills" -type f -name '*.md' -print0)
exit "$status"
