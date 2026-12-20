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
# In a UTF-8 locale macOS awk stops at a byte that is not UTF-8, and a guard that
# reads nothing allows everything.
bytes=$(printf '{"command":"git commit -m caf\351 \377","cwd":"/a\351/b"}')
in_utf8() { LC_ALL=en_US.UTF-8 bash -c '. "$1"; shift; "$@" 2>&1' _ "$REPO/hooks/lib.sh" "$@" 2>/dev/null; }
assert_eq "a payload with bytes that are not UTF-8 is still read" \
  "$(printf '%s' "$bytes" | in_utf8 json_field command | cut -c1-13)" "git commit -m"
assert_eq "and a path with them still resolves" \
  "$(in_utf8 real_path "$(printf '/nope\351/../x')")" "/x"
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

# --- Projects whose worktrees are kept anywhere
# Real repositories, because what is under test is the files git writes.
export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null
G=$(real_path "$(scratch)"); R=$G/repo; OUT=$G/elsewhere/wt
git init -q "$R"
git -C "$R" -c user.name=t -c user.email=t@example.invalid -c commit.gpgsign=false commit -q --allow-empty -m init
mkdir -p "$G/elsewhere" "$R/apps/web"
git -C "$R" worktree add -q --detach "$OUT"
git -C "$R" worktree add -q --detach "$R/.claude/worktrees/in"
mkdir -p "$OUT/src" "$OUT/.hordev/dispatch"
assert_eq "project_root of a worktree kept elsewhere is the main checkout" "$(project_root "$OUT/src")" "$R"
assert_eq "project_root of a worktree in the usual place" "$(project_root "$R/.claude/worktrees/in")" "$R"
assert_eq "project_root of a package in the main checkout" "$(project_root "$R/apps/web")" "$R"
assert_eq "project_root with no .git falls back to the path" "$(project_root "$WT/src")" "$P"
assert_eq "project_root of a plain directory is itself" "$(project_root "$G/elsewhere")" "$G/elsewhere"
assert_eq "project_worktrees lists what git lists" "$(project_worktrees "$R" | sort)" \
  "$(git -C "$R" worktree list --porcelain | sed -n 's/^worktree //p' | grep -vxF "$R" | sort)"
printf 'session s1\nprompt a.md\n' > "$OUT/$WAVE_MARKER"
assert_eq "a wave in it is found from the main checkout" "$(wave_roots "$R" s1)" "$OUT"
assert_eq "and from another worktree of the project" "$(wave_roots "$R/.claude/worktrees/in" s1)" "$OUT"
assert_eq "and listed once from inside it" "$(wave_roots "$OUT/src" s1)" "$OUT"
assert_empty "but not for another session" "$(wave_roots "$R" s2)"
# git can also write these paths relative to the directory that holds them.
printf '../../../../elsewhere/wt/.git\n' > "$R/.git/worktrees/wt/gitdir"
printf 'gitdir: ../../repo/.git/worktrees/wt\n' > "$OUT/.git"
assert_eq "relative gitdir: the wave is still found" "$(wave_roots "$R" s1)" "$OUT"
assert_eq "relative gitdir: the main checkout is still named" "$(project_root "$OUT")" "$R"
rm -rf "$OUT"
assert_empty "a registered worktree whose directory is gone has no wave" "$(wave_roots "$R" s1)"

# A path can hold a newline, a backslash or a control character. awk -v stops at the
# first and rewrites the second, and the third breaks the JSON of a refusal.
odd=$'src/a\nb\\b.ts'
assert_eq "real_path keeps a newline and a backslash" "$(real_path "/nowhere/./$odd" 2>&1)" "/nowhere/$odd"
if printf 'src/a\\b.ts\n' | path_matches_surfaces 'src/a\b.ts'; then pass "a backslash in a path is a backslash"; else fail "a backslash in a path is a backslash"; fi
assert_eq "json_escape drops other control characters" "$(json_escape $'a\bb\x01c\td\x1be\x1f')" 'abc\tde'

# The matcher reads to the end. When it stopped at the first match the writer failed,
# and pipefail made the guard refuse an agent its own file in a wave with many.
if awk 'BEGIN { print "src/a.ts"; for (i = 1; i <= 20000; i++) print "src/other/" i ".ts" }' | path_matches_surfaces src/a.ts; then
  pass "a match at the top of a long list is a match"
else
  fail "a match at the top of a long list is a match"
fi

# --- The OUTPUT grammar
PROMPT="$W/prompt.md"
parse() { printf '%s\n' "$@" > "$PROMPT"; dispatch_surfaces "$W" "$PROMPT"; }
paths() { parse "$@" | awk -F '\t' '$1 == "path" { print $2 }' | tr '\n' ' '; }

assert_eq "relative, noted, glob, directory and absolute paths parse; bullets under the next heading do not" \
  "$(paths 'TASK: x' 'OUTPUT — your entire write surface:' '- src/widget.ts' \
    '- ./test/widget.test.ts — new file' '- src/b.ts (new)' '- admin/**' '- docs/' "- $W/src/abs.ts" \
    "- $REAL/src/real.ts" 'Touch nothing else.' '' 'RULES:' '- not/a/surface.ts')" \
  "src/widget.ts test/widget.test.ts src/b.ts admin/** docs/** src/abs.ts src/real.ts "
assert_eq "a blank line after the header, a backticked path with a space, a route group" \
  "$(parse 'OUTPUT (your entire write surface):' '' '- `Sources/My View.swift` — new' '- app/(tabs)/index.tsx')" \
  "path${TAB}Sources/My View.swift${TAB}3
path${TAB}app/(tabs)/index.tsx${TAB}4"

# The block runs until something ends it, and nothing after it is dropped unsaid:
# a surface the gate missed is a file its agent is refused.
assert_eq "blank lines and a wrapped note stay inside the block" \
  "$(parse 'OUTPUT:' '- src/a.ts — the parser, which' '  reads both formats' '' '- src/b.ts')" \
  "path${TAB}src/a.ts${TAB}2
path${TAB}src/b.ts${TAB}5"
for h in '## Read first' 'READ FIRST' 'VERIFY — paste the output:' '**Read first**' '---'; do
  assert_eq "a heading ends the block, and a path under it is not a surface but is named: $h" \
    "$(parse 'OUTPUT:' '- src/a.ts' "$h" '- docs/a.md')" "path${TAB}src/a.ts${TAB}2
other${TAB}docs/a.md${TAB}4"
done
assert_eq "so does a line ending in a colon, once a sentence has closed the block" \
  "$(parse 'OUTPUT:' '- src/a.ts' 'Touch nothing else.' '' 'Read first:' '- docs/a.md')" "path${TAB}src/a.ts${TAB}2
other${TAB}docs/a.md${TAB}6"
assert_eq "what is named outside the block: files and folders, not words, counts or commands" \
  "$(parse 'INPUT:' '- docs/before.md' 'OUTPUT:' '- src/a.ts' '' 'ACCEPTANCE' '- docs/img/help.png: the help text' \
     "- $W/src/b.ts" '- `src/my file.ts` — read it' '- src/ingest/ stays as it is' '- 12/12 passing' '- approves' \
     '- `npm test` must pass' '- and/or' '- docs/img/help.png again')" \
  "path${TAB}src/a.ts${TAB}4
other${TAB}docs/img/help.png${TAB}7
other${TAB}src/b.ts${TAB}8
other${TAB}src/my file.ts${TAB}9
other${TAB}src/ingest/${TAB}10
other${TAB}docs/img/help.png${TAB}15"

assert_eq "sentences in a list after the block are not surfaces" \
  "$(parse 'OUTPUT:' '- src/a.ts' 'Touch nothing else.' '' '- run the tests' '- `npm test` must pass' '- Read docs/a.md first')" \
  "path${TAB}src/a.ts${TAB}2"
assert_eq "a note may wrap onto a line that is only a path" \
  "$(parse 'OUTPUT:' '- src/a.ts — replaces' '  src/old.ts' '- `src/b.ts` (was' '  src/older.ts)')" \
  "path${TAB}src/a.ts${TAB}2
path${TAB}src/b.ts${TAB}4"

# Forms real prompts used that a parser should not guess at.
bad() { local name=$1 want=$2; shift 2; assert_contains "$name" "$(parse "$@")" "$want"; }
bad "several files in one bullet" "bad${TAB}2${TAB}one path per bullet" 'OUTPUT:' '- src/a.test.ts, src/b.test.ts (all new)'
bad "several backticked files in one bullet" "bad${TAB}2${TAB}one path per bullet" 'OUTPUT:' '- `src/a.ts`, `src/b.ts`'
bad "prose after the path" "bad${TAB}2" 'OUTPUT:' '- wrangler.toml: in [vars], a commented-out ID'
bad "an instruction instead of a path" "bad${TAB}2" 'OUTPUT:' '- delete src/.gitkeep once the JSON exists'
for b in 'src/a.ts:12' 'src/a.ts:12-40' '[src/a.ts](src/a.ts)' 'src/a.ts(new)' 'src//a.ts' 'src/./a.ts' '!src/config.ts' "$W//src/a.ts" \
  'src/a.ts:authorize' 'tests/test_a.py::test_b' 'src/a.ts:L12' 'new:src/a.ts' 'src/a.ts#L12' 'src/a.ts@main' 'src/widgets/...' \
  'src/widgets/…' 'src\a.ts' '@/lib/a.ts' '$worktree/src/a.ts' '%WT%/src/a.ts' '“src/a.ts”' '‘src/a.ts’' '**src/a.ts**' 'src/@(a).ts' \
  'src/*.ts?(x)' 'src/a.ts—new' 'src/a.ts→src/b.ts' '`src/a.ts (new)`' '“src/widgets/”' '‘src/widgets/’' $'src/a.ts\302\240'; do
  bad "a form that no file can match: $b" "bad${TAB}2${TAB}not a path as it is on disk" 'OUTPUT:' "- $b"
done
assert_eq "parentheses and digits that can be on disk are kept" "$(paths 'OUTPUT:' '- app/(tabs)/a.ts' '- docs/v1.2/notes' '- src/a(1).ts' '- a/.github/x.yml')" \
  "app/(tabs)/a.ts docs/v1.2/notes src/a(1).ts a/.github/x.yml "
assert_eq "so are names that look like one of those forms" \
  "$(paths 'OUTPUT:' '- app/[...slug]/page.tsx' '- app/@modal/(...)photo/page.tsx' '- @types/a.d.ts' '- img/a@2x.png' '- src/#x.ts' '- C#/a.md' \
     '- `docs/Plan — v2.md`' '- docs/日本語.md' '- src/routes/+page.svelte' '- **/*.test.ts' '- .//src/a.ts' '- {{cookiecutter.slug}}/setup.py')" \
  'app/[...slug]/page.tsx app/@modal/(...)photo/page.tsx @types/a.d.ts img/a@2x.png src/#x.ts C#/a.md docs/Plan — v2.md docs/日本語.md src/routes/+page.svelte **/*.test.ts src/a.ts {{cookiecutter.slug}}/setup.py '
# A note swallowed the second file of such a bullet, and its agent was refused it.
for b in 'src/a.ts (new), src/b.ts (new)' '`src/a.ts` (new), `src/b.ts` (new)' 'src/a.ts (new) and src/b.ts' 'src/a.ts — and src/b.ts' \
  'src/a.ts (plus src/a.test.ts)' 'src/a.ts -- & src/b.ts'; do
  bad "a note that goes on to a second file: $b" "bad${TAB}2${TAB}one path per bullet" 'OUTPUT:' "- $b"
done
assert_eq "a note that only mentions one is a note" \
  "$(paths 'OUTPUT:' '- src/a.ts (was src/old.ts)' '- src/b.ts — reads config.json, package.json' '- src/c.ts (new) and nothing else' \
     '- src/d.ts — and its types' '- src/e.ts (new), e.g. the parser')" "src/a.ts src/b.ts src/c.ts src/d.ts src/e.ts "
bad "a path with a space is told to use backticks" "backticks" 'OUTPUT:' '- src/My View.swift'
for b in '## OUTPUT' '**OUTPUT:**' 'Output:' '- OUTPUT:' '  OUTPUT:' '> OUTPUT:' '__Output__' '## OUTPUT — your entire write surface' '**Output** (nothing else)'; do
  bad "a heading that does not open the block: $b" "bad${TAB}2${TAB}the block opens with the bare word OUTPUT" 'TASK: x' "$b" '- src/a.ts'
done
bad "the first such heading is the one named" "bad${TAB}2${TAB}the block opens with the bare word OUTPUT" 'TASK: x' '## Output' '- src/a.ts' '**OUTPUT:**'
assert_eq "a heading like that before the block is no matter" \
  "$(parse '## Output' 'See below.' 'OUTPUT:' '- src/a.ts')" "path${TAB}src/a.ts${TAB}4"
bad "a sentence that opens with Output is no such heading" "bad${TAB}0${TAB}no OUTPUT block" 'TASK: x' 'Output goes to the terminal.'
printf '%s\n' 'OUTPUT:' '- src/a.ts' '## READ' '- /x/a\bd/src/c.ts' > "$SCRATCH_ROOT/slash.md"
assert_eq "a worktree whose name holds a backslash" "$(dispatch_surfaces '/x/a\bd' "$SCRATCH_ROOT/slash.md")" \
  "path${TAB}src/a.ts${TAB}2"$'\n'"other${TAB}src/c.ts${TAB}4"
for b in '**Create:**' 'CREATE:' '## New files'; do
  bad "a label that ends the block at once: $b" "bad${TAB}2${TAB}a heading, so it ended the OUTPUT block before any path" 'OUTPUT:' "$b" '- src/new.ts'
done
bad "a path into another worktree" "outside this worktree" 'OUTPUT:' '- /somewhere/else/.claude/worktrees/other/x.ts'
bad "a path that climbs out" "climbs out" 'OUTPUT:' '- ../sibling/x.ts'
bad "no OUTPUT block" "no OUTPUT block" 'TASK: x' 'INPUT:' '- src/a.ts'
bad "an OUTPUT block with no bullets" "lists no paths" 'OUTPUT:' 'Touch nothing.'
bad "a bullet after a sentence" "bad${TAB}4${TAB}bullet after the OUTPUT block" 'OUTPUT:' '- src/a.ts' 'and its test:' '- test/a.ts'
bad "a bullet after the sentence that closes the block" "bad${TAB}5${TAB}bullet after the OUTPUT block" 'OUTPUT:' '- src/a.ts' 'Touch nothing else.' '' '- src/b.ts'
bad "a sentence between the header and the bullets" "bad${TAB}3${TAB}bullet after the OUTPUT block" 'OUTPUT:' 'You may write only these:' '- src/a.ts'
bad "a numbered item" "bad${TAB}3${TAB}a path needs a - bullet" 'OUTPUT:' '- src/a.ts' '2. src/b.ts'
bad "a file with no extension after a sentence" "bad${TAB}4${TAB}bullet after the OUTPUT block" 'OUTPUT:' '- src/a.ts' 'and:' '- Makefile'
bad "a backticked path after a sentence" "bad${TAB}4${TAB}bullet after the OUTPUT block" 'OUTPUT:' '- src/a.ts' 'and:' '- `src/my file.ts` — new'
bad "an indented path with no bullet" "bad${TAB}3${TAB}a path needs a - bullet" 'OUTPUT:' '- src/a.ts' '  src/b.ts'
bad "another kind of bullet" "bad${TAB}3${TAB}a path needs a - bullet" 'OUTPUT:' '- src/a.ts' '+ src/b.ts'
bad "a numbered item with words after it" "bad${TAB}3${TAB}a path needs a - bullet" 'OUTPUT:' '- src/a.ts' '2. src/b.ts and its types'
bad "a path with no bullet" "bad${TAB}3${TAB}a path needs a - bullet" 'OUTPUT:' '- src/a.ts' 'src/b.ts'
bad "two OUTPUT blocks" "second OUTPUT block" 'OUTPUT:' '- a.ts' '' 'OUTPUT:' '- b.ts'
bad "a path on the OUTPUT line" "bad${TAB}1${TAB}a path needs a - bullet" 'OUTPUT: src/a.ts and' '- test/a.ts'
bad "a path on the OUTPUT line, after a dash" "bad${TAB}1${TAB}a path needs a - bullet" 'OUTPUT — src/a.ts'
assert_eq "words after OUTPUT are not a path" \
  "$(parse 'OUTPUT (under src/, nothing else):' '- src/a.ts')$(parse 'OUTPUT — your entire write surface, relative to /w:' '- src/a.ts')" \
  "path${TAB}src/a.ts${TAB}2path${TAB}src/a.ts${TAB}2"
bad "a bullet under a bullet" "bad${TAB}3${TAB}a bullet under a bullet" 'OUTPUT:' '- src/components' '  - Button.tsx'
assert_eq "a list indented as a whole is one level" "$(paths 'OUTPUT:' '  - src/a.ts' '  - src/b.ts')" "src/a.ts src/b.ts "
# The label that ended the block is named, because the reader cannot see where it ended.
bad "labels under OUTPUT" 'ended at line 2 (Create:)' 'OUTPUT:' 'Create:' '- src/new.ts' 'Modify:' '- src/old.ts'

# As written these match no file, so the guard would refuse the agent its own.
for b in '"src/a.ts"' "'src/a.ts'" '`"src/a.ts"`' 'src/a.ts;' 'src/a.ts.' 'src/components:' '`src/{a,b}.ts`' \
  '<path/to/file>' '~/w/src/a.ts' '$WORKTREE/src/a.ts' '${WT}/src/a.ts'; do
  bad "not a path as it is on disk: $b" "bad${TAB}2${TAB}not a path as it is on disk" 'OUTPUT:' "- $b"
done
for b in none None nothing N/A; do
  bad "a task that writes nothing: $b" "bad${TAB}2${TAB}a task that writes nothing" 'OUTPUT:' "- $b"
done
bad "OUTPUT: none" "leave a task that writes nothing out of the wave" 'OUTPUT: none'
assert_eq "names that only look odd are paths" \
  "$(paths 'OUTPUT:' '- app/routes/$id.tsx' '- app/routes/{-$lang}.tsx' '- `docs/a, b.md`' '- .env.example' '- src/a?.ts' \
     '- src/@types/x.d.ts' '- Makefile' '- src/a.ts -- new' '- src/b.ts # generated')" \
  'app/routes/$id.tsx app/routes/{-$lang}.tsx docs/a, b.md .env.example src/a?.ts src/@types/x.d.ts Makefile src/a.ts src/b.ts '

matches() { if printf '%s\n' "$2" | path_matches_surfaces "$1"; then echo yes; else echo no; fi; }
assert_eq "an exact path" "$(matches src/a.ts src/a.ts)" yes
assert_eq "** crosses directories" "$(matches admin/pages/x/index.tsx 'admin/**')" yes
assert_eq "**/ matches the top level too" "$(matches a.test.ts '**/a.test.ts')" yes
assert_eq "* stays within one directory" "$(matches src/deep/a.ts 'src/*.ts')" no
assert_eq "? is one character" "$(matches src/a1.ts 'src/a?.ts')$(matches src/a.ts 'src/a?.ts')$(matches src/a12.ts 'src/a?.ts')" yesnono
assert_eq "? does not cross a directory" "$(matches src/a/b.ts 'src/a?b.ts')" no
assert_eq "brackets are literal" "$(matches 'app/[id]/page.tsx' 'app/[id]/*')" yes
assert_eq "a bracket is not a character class" "$(matches app/i/page.tsx 'app/[id]/*')" no
assert_eq "a dot is literal" "$(matches src/axts 'src/a.ts')" no
assert_eq "no pattern covers nothing" "$(matches src/a.ts '')" no
# In a UTF-8 locale macOS awk and sort take many different names for equal.
for loc in en_US.UTF-8 C.UTF-8 C; do
  inloc() { LC_ALL=$loc bash -c '. "$1"; printf "%s\n" "$2" | path_matches_surfaces "$3" && echo yes || echo no' _ "$REPO/hooks/lib.sh" "$@" 2>/dev/null; }
  assert_eq "$loc: another name in Japanese is another file" "$(inloc 'docs/日本語.md' 'docs/日本人.md')" no
  assert_eq "$loc: ? is one character of any script" "$(inloc 'docs/caf?.md' 'docs/café.md')$(inloc 'docs/?.md' 'docs/日.md')$(inloc 'docs/?.md' 'docs/日本.md')" yesyesno
done

finish
