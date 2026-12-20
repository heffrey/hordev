#!/usr/bin/env bash
# hooks/lib.sh: what the hooks and the wave gate share.
set -uo pipefail
. "$(dirname "$0")/lib.sh"
. "$REPO/hooks/lib.sh"

TAB=$(printf '\t')
assert_eq() { if [ "$2" = "$3" ]; then pass "$1"; else fail "$1" "expected: $3 | got: $2"; fi; }

# --- JSON
payload='{"session_id":"s1","cwd":"/a b","tool_name":"Write","tool_input":{"content":"x \"file_path\": \"no\"","file_path":"/a b/c\\d.ts"},"n":1}'
assert_eq "a top-level field" "$(printf '%s' "$payload" | json_field cwd)" "/a b"
assert_eq "a field after tool_input, unescaped, not the copy quoted inside content" \
  "$(printf '%s' "$payload" | json_field file_path tool_input)" '/a b/c\d.ts'
assert_empty "a missing field prints nothing" "$(printf '%s' "$payload" | json_field agent_id)"
assert_eq "newlines, tabs and quotes come back" \
  "$(printf '%s' '{"command":"echo \"a\"\n\tb"}' | json_field command)" "$(printf 'echo "a"\n\tb')"
msg=$(printf 'say "hi"\\\n\tend')
assert_eq "json_escape round-trips through json_field" \
  "$(printf '{"m":"%s"}' "$(json_escape "$msg")" | json_field m)" "$msg"
assert_json "json_escape makes valid JSON" "{\"m\":\"$(json_escape "$msg")\"}"

# --- Paths
W=$(scratch)
REAL=$(cd -P "$W" && pwd -P)
mkdir -p "$W/src"
ln -s "$W/src" "$W/link"
assert_eq "a relative path resolves against the base" "$(real_path src/new/x.ts "$W")" "$REAL/src/new/x.ts"
assert_eq "dots are removed" "$(real_path "$W/src/../src/./x.ts")" "$REAL/src/x.ts"
assert_eq "a symlinked directory resolves, for a file that does not exist" "$(real_path "$W/link/x.ts")" "$REAL/src/x.ts"
assert_eq "the root survives" "$(real_path /)" "/"

# --- The wave marker
P=$(real_path "$(scratch)")
WT="$P/.claude/worktrees/one"
mkdir -p "$WT/.hordev/dispatch" "$WT/src/deep" "$P/.claude/worktrees/two" "$P/apps/web"
printf 'OUTPUT:\n- src/a.ts\n' > "$WT/.hordev/dispatch/a.md"
printf 'OUTPUT:\n- src/old.ts\n' > "$WT/.hordev/dispatch/last-week.md"
assert_empty "no marker, no wave, prompts or not" "$(wave_roots "$WT" s1)"
printf 'session s1\nprompt a.md\n' > "$WT/.hordev/dispatch/.active"
assert_eq "found from below" "$(wave_root "$WT/src/deep/new.ts" s1)" "$WT"
assert_eq "found when the session sits in the main checkout" "$(wave_roots "$P" s1)" "$WT"
assert_eq "and from a package inside it" "$(wave_roots "$P/apps/web" s1)" "$WT"
assert_eq "listed once when the session sits in the worktree" "$(wave_roots "$WT/src" s1)" "$WT"
assert_empty "another session's marker is not this session's wave" "$(wave_roots "$WT" s2)"
assert_empty "the main checkout has no wave of its own" "$(wave_root "$P/src/a.ts" s1)"
assert_eq "only this wave's prompts count" "$(wave_surfaces "$WT")" "src/a.ts"
printf 'session -\nprompt a.md\n' > "$WT/.hordev/dispatch/.active"
assert_eq "an unknown session id matches any session" "$(wave_roots "$WT" s2)" "$WT"
: > "$WT/.hordev/dispatch/.active"
assert_empty "a marker naming no session is not a wave" "$(wave_roots "$WT" s1)"

# --- The OUTPUT grammar
PROMPT="$W/prompt.md"
parse() { printf '%s\n' "$@" > "$PROMPT"; dispatch_surfaces "$W" "$PROMPT"; }
paths() { parse "$@" | awk -F '\t' '$1 == "path" { print $2 }' | tr '\n' ' '; }

assert_eq "relative, noted, glob, directory and absolute paths parse; bullets after the block do not" \
  "$(paths 'TASK: x' 'OUTPUT — your entire write surface:' '- src/widget.ts' \
    '- ./test/widget.test.ts — new file' '- src/b.ts (new)' '- admin/**' '- docs/' "- $W/src/abs.ts" \
    "- $REAL/src/real.ts" 'Touch nothing else.' '' '- not/a/surface.ts')" \
  "src/widget.ts test/widget.test.ts src/b.ts admin/** docs/** src/abs.ts src/real.ts "
assert_eq "a blank line after the header, a backticked path with a space, a route group" \
  "$(parse 'OUTPUT (your entire write surface):' '' '- `Sources/My View.swift` — new' '- app/(tabs)/index.tsx')" \
  "path${TAB}Sources/My View.swift${TAB}3
path${TAB}app/(tabs)/index.tsx${TAB}4"

# Forms real prompts used that a parser should not guess at.
bad() { local name=$1 want=$2; shift 2; assert_contains "$name" "$(parse "$@")" "$want"; }
bad "several files in one bullet" "bad${TAB}2${TAB}one path per bullet" 'OUTPUT:' '- src/a.test.ts, src/b.test.ts (all new)'
bad "several backticked files in one bullet" "bad${TAB}2${TAB}one path per bullet" 'OUTPUT:' '- `src/a.ts`, `src/b.ts`'
bad "prose after the path" "bad${TAB}2" 'OUTPUT:' '- wrangler.toml: in [vars], a commented-out ID'
bad "an instruction instead of a path" "bad${TAB}2" 'OUTPUT:' '- delete src/.gitkeep once the JSON exists'
bad "a path into another worktree" "outside this worktree" 'OUTPUT:' '- /somewhere/else/.claude/worktrees/other/x.ts'
bad "a path that climbs out" "climbs out" 'OUTPUT:' '- ../sibling/x.ts'
bad "no OUTPUT block" "no OUTPUT block" 'TASK: x' 'INPUT:' '- src/a.ts'
bad "an OUTPUT block with no bullets" "lists no paths" 'OUTPUT:' 'Touch nothing.'
bad "two OUTPUT blocks" "second OUTPUT block" 'OUTPUT:' '- a.ts' '' 'OUTPUT:' '- b.ts'

matches() { if printf '%s\n' "$2" | path_matches_surfaces "$1"; then echo yes; else echo no; fi; }
assert_eq "an exact path" "$(matches src/a.ts src/a.ts)" yes
assert_eq "** crosses directories" "$(matches admin/pages/x/index.tsx 'admin/**')" yes
assert_eq "**/ matches the top level too" "$(matches a.test.ts '**/a.test.ts')" yes
assert_eq "* stays within one directory" "$(matches src/deep/a.ts 'src/*.ts')" no
assert_eq "brackets are literal" "$(matches 'app/[id]/page.tsx' 'app/[id]/*')" yes
assert_eq "a bracket is not a character class" "$(matches app/i/page.tsx 'app/[id]/*')" no
assert_eq "a dot is literal" "$(matches src/axts 'src/a.ts')" no
assert_eq "no pattern covers nothing" "$(matches src/a.ts '')" no

finish
