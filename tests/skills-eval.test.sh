#!/usr/bin/env bash
# Deterministic skill hygiene, overlay integrity, hook syntax, and cross-skill
# architecture contract checks. Runs as part of tests/run.sh and CI.
set -uo pipefail
. "$(dirname "$0")/lib.sh"

MAX_LINES=200
MAX_WORDS=1600

# 1. Every SKILL.md obeys frontmatter, trigger wording, and its size budget. A
#    line cap alone is met by writing longer lines, so words are capped too.
for f in "$REPO"/skills/*/SKILL.md; do
  dir=$(basename "$(dirname "$f")")
  lines=$(wc -l < "$f" | tr -d ' ')
  if [ "$lines" -le "$MAX_LINES" ]; then
    pass "$dir: line count ($lines <= $MAX_LINES)"
  else
    fail "$dir: line count ($lines > $MAX_LINES)"
  fi
  words=$(wc -w < "$f" | tr -d ' ')
  if [ "$words" -le "$MAX_WORDS" ]; then
    pass "$dir: word count ($words <= $MAX_WORDS)"
  else
    fail "$dir: word count ($words > $MAX_WORDS)"
  fi

  name=$(awk 'NR==1 && $0=="---" { in_fm=1; next } in_fm && $0=="---" { exit } in_fm && /^name:/ { sub(/^name:[[:space:]]*/, ""); print; exit }' "$f")
  if [ "$name" = "$dir" ]; then
    pass "$dir: frontmatter name matches directory"
  else
    fail "$dir: frontmatter name '$name' != '$dir'"
  fi

  desc=$(awk 'NR==1 && $0=="---" { in_fm=1; next } in_fm && $0=="---" { exit } in_fm && /^description:/ { sub(/^description:[[:space:]]*/, ""); print; exit }' "$f")
  case "$desc" in
    "Use when "* | "Use after "* | "Use before "*) pass "$dir: description starts with trigger clause" ;;
    *) fail "$dir: description must start with 'Use when/after/before', got: $desc" ;;
  esac
done

# 2. Every referenced overlays/*.md exists (local or <skill>/overlays/*.md),
#    and every overlay file is referenced by its parent SKILL.md.
for f in "$REPO"/skills/*/SKILL.md; do
  skill_dir=$(dirname "$f")
  dir=$(basename "$skill_dir")
  refs=$(grep -oE '([a-z0-9-]+/)?overlays/[a-z0-9-]+\.md' "$f" 2>/dev/null | sort -u || true)
  if [ -n "$refs" ]; then
    while IFS= read -r ref; do
      [ -n "$ref" ] || continue
      case "$ref" in
        overlays/*) target="$skill_dir/$ref" ;;
        *) target="$REPO/skills/$ref" ;;
      esac
      if [ -r "$target" ]; then
        pass "$dir: overlay $ref exists"
      else
        fail "$dir: dangling overlay reference $ref"
      fi
    done <<< "$refs"
  fi
done

for ov in "$REPO"/skills/*/overlays/*.md; do
  [ -r "$ov" ] || continue
  skill_dir=$(dirname "$(dirname "$ov")")
  dir=$(basename "$skill_dir")
  base="overlays/$(basename "$ov")"
  if grep -qF "$base" "$skill_dir/SKILL.md"; then
    pass "$dir: $base is referenced by SKILL.md"
  else
    fail "$dir: orphan overlay $base not referenced by SKILL.md"
  fi
done

# 3. No machine-specific personal paths in skills, overlays, hooks, or scripts.
#    writing-hordev-skills/SKILL.md names /Users/<name>/ and /home/<name>/ as
#    explicit examples of what to forbid, so strip those literal placeholders.
leaks=$(grep -rnE '/(Users|home)/[A-Za-z0-9._-]+' "$REPO/skills" "$REPO/hooks" "$REPO/scripts" 2>/dev/null \
  | grep -vE '/(Users|home)/<name>' || true)
assert_empty "no machine-specific /Users/ or /home/ paths in repo" "$leaks"

# 4. Cross-skill architectural contracts.
using=$(cat "$REPO/skills/using-hordev/SKILL.md")
assert_contains "using-hordev runs writing-tdds on sonnet" "$using" 'one `sonnet` agent with `writing-tdds`'
assert_contains "using-hordev dispatches fresh opus for horde-qa" "$using" 'one fresh `opus` agent'
assert_contains "using-hordev defines explore and ship modes" "$using" 'Run modes (`explore` vs `ship`)'

rapid=$(cat "$REPO/skills/rapid-spec/SKILL.md")
assert_contains "rapid-spec includes Mode field" "$rapid" '**Mode:** `explore` or `ship`'
assert_contains "rapid-spec preserves verbatim request" "$rapid" 'The request, verbatim'

dispatch=$(cat "$REPO/skills/dispatching-hordes/SKILL.md")
assert_contains "dispatching-hordes specifies sonnet cascade retry" "$dispatch" 'Escalate retry to fresh `sonnet`'
assert_contains "dispatching-hordes documents subagent-guard hook" "$dispatch" 'hooks/subagent-guard.sh'
assert_contains "dispatching-hordes documents subagent-stop hook" "$dispatch" 'hooks/subagent-stop.sh'

improve=$(cat "$REPO/skills/improving-hordev/SKILL.md")
assert_contains "improving-hordev routes amendments to overlays" "$improve" 'overlays/<stack>.md'
assert_contains "improving-hordev routes mechanical rules to hooks" "$improve" 'Deterministic hook (`hooks/`)'

race=$(cat "$REPO/skills/racing-prototypes/SKILL.md")
assert_not_contains "racing-prototypes has no stale loser-deletion battle cry" "$race" 'Every loser gets deleted'

# 5. Every rule in skill-anchors.txt is still in the skill that owns it.
owner=""
text=""
while IFS= read -r row; do
  case "$row" in '' | '#'*) continue ;; esac
  skill=${row%% | *}
  phrase=${row#* | }
  if [ "$skill" != "$owner" ]; then
    owner=$skill
    case "$skill" in */*) file=$skill ;; *) file=$skill/SKILL.md ;; esac
    text=$(tr -s '[:space:]' ' ' < "$REPO/skills/$file")
  fi
  case "$text" in
    *"$phrase"*) pass "$skill: has \"$phrase\"" ;;
    *) fail "$skill: lost \"$phrase\"" ;;
  esac
done < "$REPO/tests/skill-anchors.txt"

# 6. Every skill has at least one behavioral scenario.
for f in "$REPO"/skills/*/SKILL.md; do
  dir=$(basename "$(dirname "$f")")
  if grep -q '^ID:' "$REPO/evals/scenarios/$dir.md" 2>/dev/null; then
    pass "$dir: has an eval scenario"
  else
    fail "$dir: no scenario in evals/scenarios/$dir.md"
  fi
done

# 7. Hooks JSON validity, executable bits, and bash syntax check.
assert_json "hooks/hooks.json is valid JSON" "$(cat "$REPO/hooks/hooks.json")"
for h in "$REPO"/hooks/*.sh; do
  base=$(basename "$h")
  if bash -n "$h"; then
    pass "hooks/$base passes bash -n"
  else
    fail "hooks/$base failed bash -n"
  fi
  if [ -x "$h" ]; then
    pass "hooks/$base is executable"
  else
    fail "hooks/$base is not executable"
  fi
done

# The guard only ever sees the tools its matcher names.
matcher=$(tr -d '\n' < "$REPO/hooks/hooks.json" | sed 's/.*"PreToolUse"[^"]*"matcher": *"\([^"]*\)".*/\1/')
for tool in Bash EnterWorktree Edit Write NotebookEdit; do
  case "|$matcher|" in
    *"|$tool|"*) pass "PreToolUse matcher names $tool" ;;
    *) fail "PreToolUse matcher names $tool" "matcher: $matcher" ;;
  esac
done

# No pipe into grep -q. It stops reading at the first match, the writer fails, and
# pipefail turns "found" into "not found" now and then. Use a here-string.
early=$(cd "$REPO" && grep -rnE '(^|[^|])\|[[:space:]]*([A-Z_]+=[^ ]* )?grep( -[A-Za-z]+)* -[A-Za-z]*q' hooks skills scripts evals tests --include='*.sh' | grep -v ':[[:space:]]*#')
assert_empty "no script pipes into grep -q" "$early"

# 8. The eval runner accepts every scenario file.
eval_out=$(bash "$REPO/evals/run-evals.sh" --dry-run 2>&1)
eval_rc=$?
assert_status "evals/run-evals.sh --dry-run exits 0" "$eval_rc" 0
assert_contains "evals dry-run validates scenarios" "$eval_out" '0 failed'

finish
