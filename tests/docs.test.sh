#!/usr/bin/env bash
set -uo pipefail
. "$(dirname "$0")/lib.sh"
D="$REPO"

flat() { tr '\n' ' ' < "$D/$1" | tr -s ' \t'; }
section() { awk -v h="$2" 'f && /^## /{exit} $0==h{f=1} f' "$D/$1" | tr '\n' ' ' | tr -s ' \t'; }
# has NAME TEXT PHRASE / lacks NAME TEXT PHRASE (fixed string); has_re / lacks_re (ERE, case-insensitive)
has()      { case "$2" in *"$3"*) pass "$1" ;; *) fail "$1" "missing: $3" ;; esac; }
lacks()    { case "$2" in *"$3"*) fail "$1" "present: $3" ;; *) pass "$1" ;; esac; }
has_re()   { if printf '%s' "$2" | grep -Eiq -- "$3"; then pass "$1"; else fail "$1" "no match: $3"; fi; }
lacks_re() { if printf '%s' "$2" | grep -Eiq -- "$3"; then fail "$1" "matches: $3"; else pass "$1"; fi; }
nonempty() { [ -s "$D/$2" ] && pass "$1" || fail "$1" "$2 missing or empty"; }
events()   { grep -o '"[A-Za-z]*": \[' "$D/hooks/hooks.json" | grep -v '"hooks"' | tr -d '": ['; }
hooksh()   { grep -o 'hooks/[a-z-]*\.sh' "$D/hooks/hooks.json" | sed 's#hooks/##'; }
readme_pairs() { awk -F'|' '/^\| *(Extract|Design|Cut|Swarm|Verify|Reflect) *\|/ {
  st=$2; sk=$3; md=$4; gsub(/^ +| +$/,"",st); n=split(sk,a,"`"); s="";
  for(i=2;i<=n;i+=2) s=s (s?",":"") a[i]; split(md,w," "); print st "|" s "|" w[1] }' "$D/README.md"; }
skill_pairs() { awk '
 function emit(){ if(st!=""){ m="opus"; if(match(body,/haiku|sonnet|opus/)) m=substr(body,RSTART,RLENGTH);
   h=body; sub(/ — .*/,"",h); n=split(h,a,"`"); s=""; for(i=2;i<=n;i+=2) s=s (s?",":"") a[i]; print st "|" s "|" m } st="";body="" }
 /^[0-9]\. \*\*/ { emit(); st=$0; sub(/^[0-9]\. \*\*/,"",st); sub(/\*\*.*/,"",st); body=$0; sub(/^[0-9]\. \*\*[^*]*\*\* */,"",body); next }
 st!="" && /^$/ { emit(); next }
 /^## / { emit(); next }
 st!="" { body=body " " $0 }
 END{emit()}' "$D/skills/using-hordev/SKILL.md"; }

R=$(flat README.md); C=$(flat CLAUDE.md); T=$(flat CONTRIBUTING.md); L=$(flat CHANGELOG.md)
for f in README.md CLAUDE.md CONTRIBUTING.md CHANGELOG.md; do nonempty "$f is readable" "$f"; done
ST=$(section README.md '## Status')
has "readme: Status section exists" "$ST" '## Status'
lacks_re "readme: Status no longer says Early" "$ST" '(^|[^a-z])early([^a-z]|$)'
[ "$(grep -Ec '^Stable\. Version [0-9]+\.[0-9]+\.[0-9]+\.$' "$D/README.md")" = 1 ] \
  && pass "readme: one 'Stable. Version X.Y.Z.' line" || fail "readme: one 'Stable. Version X.Y.Z.' line"

out=$(cd "$D" && scripts/version.sh 2>&1); st=$?
assert_status "version.sh finds all four sites and they agree" "$st" 0
assert_contains "version.sh output ends 'all agree'" "$out" 'all agree at'
[ "$(grep -Ec '^Version [0-9]+\.[0-9]+\.[0-9]+\. The plugin manifest' "$D/CLAUDE.md")" = 1 ] \
  && pass "claude: one 'Version X.Y.Z. The plugin manifest' line" || fail "claude: version line"
vs=$(flat scripts/version.sh)
has "version.sh README site follows the Stable line" "$vs" 'README.md:^Stable\. Version'
lacks "version.sh README site no longer matches Early" "$vs" '^Early'

P=$(section README.md '## What 1.0 promises')
has "readme: section What 1.0 promises exists" "$P" '## What 1.0 promises'
for t in HORDEV_HOME HORDEV_REFLECT HORDEV_CONVERGE_RUNS HORDEV_CONVERGE_PROJECTS HORDEV_GUARD HORDEV_ID_IGNORE \
  check-dispatch.sh check-ids.sh validate-run-log.sh tally-classes.sh 'WORKTREE:' 'dispatch/.active' run-log.md \
  assumptions.md '~/.claude/hordev/proposed-amendments.md' runs.md reflected dormant OUTPUT 'skill names' 'overlays' 'evals'; do
  has "readme promises: $t" "$P" "$t"
done
for d in 'specs/' 'tdds/' 'dispatch/'; do has "readme promises path: $d" "$P" "$d"; done
has_re "readme promises: says what is not promised" "$P" 'not promised|not part of the promise|not covered'
has_re "readme promises: names the run log's five fields or its classes" "$P" 'five|classes'
lacks "readme: does not link the local contract file" "$R" 'contracts-1.0'
lacks "readme: does not link .hordev/ files" "$R" '](.hordev/'

for v in HORDEV_HOME HORDEV_REFLECT HORDEV_CONVERGE_RUNS HORDEV_CONVERGE_PROJECTS HORDEV_GUARD HORDEV_ID_IGNORE; do
  if grep -rq "$v" "$D/hooks" "$D/skills"; then pass "code reads $v"; else fail "code reads $v" "not in hooks/ or skills/"; fi
done
for s in skills/dispatching-hordes/check-dispatch.sh skills/assumption-ledger/check-ids.sh \
  skills/improving-hordev/validate-run-log.sh skills/improving-hordev/tally-classes.sh; do
  [ -f "$D/$s" ] && pass "script exists: $s" || fail "script exists: $s"
  # The README promises their exit codes, so each has to say what they are.
  has_re "its header states its exit codes: ${s##*/}" "$(awk '!/^#/{exit} {print}' "$D/$s" | tr '\n' ' ')" 'Exit 0 .*[12] '
done
# The grammar is promised, so the README states it. skills/*/overlays/ are not promised.
for t in 'one path or glob per bullet' 'read the same way in every 1.x' 'in backticks' '`**`' 'trailing `/`' 'until the next heading'; do
  has "readme promises the OUTPUT grammar: $t" "$P" "$t"
done
for tok in 'dispatch/.active' 'run-log.md' 'WORKTREE:'; do
  if grep -rqF "$tok" "$D/skills" "$D/hooks"; then pass "repo uses $tok"; else fail "repo uses $tok"; fi
done
for tok in reflected dormant runs.md; do
  if grep -qF "$tok" "$D/hooks/reflect.sh"; then pass "reflect.sh uses $tok"; else fail "reflect.sh uses $tok"; fi
done
for s in $(grep -o '[a-z][a-z-]*\.sh' "$D/README.md" | sort -u); do
  if [ -n "$(find "$D/hooks" "$D/skills" "$D/scripts" "$D/tests" "$D/evals" -name "$s" 2>/dev/null)" ]; then
    pass "readme names real script: $s"; else fail "readme names real script: $s" "no such file"; fi
done

n=0
for e in $(events); do n=$((n+1)); has "readme names event: $e" "$ST" "\`$e\`"; has "claude Status names event: $e" "$(section CLAUDE.md '## Status')" "\`$e\`"; done
[ "$n" -ge 4 ] && pass "hooks.json yielded $n events" || fail "hooks.json yielded events" "got $n"
for h in $(hooksh); do has "readme names hook: $h" "$R" "$h"; has "claude names hook: $h" "$C" "$h"; done
for e in $(grep -o '`[A-Z][A-Za-z]*`' "$D/README.md" | tr -d '`' | sort -u | grep -E '^(PreToolUse|PostToolUse|SessionStart|SessionEnd|SubagentStart|SubagentStop|Stop|UserPromptSubmit|Notification|PreCompact|PermissionRequest)$'); do
  if events | grep -qx "$e"; then pass "readme event is registered: $e"; else fail "readme event is registered: $e"; fi
done

has "readme: enforcement only in an open wave" "$R" 'open wave'
has "readme: HORDEV_GUARD=off" "$R" 'HORDEV_GUARD=off'
lacks "readme: no HORDEV_GUARD=on" "$R" 'HORDEV_GUARD=on'
has "readme: guard is a guardrail" "$R" 'guardrail'
lacks_re "readme: guard is not called a sandbox" "$(printf '%s' "$R" | sed 's/not a sandbox//Ig')" 'sandbox'
has "readme: git fetch is allowed" "$R" 'git fetch'
has "readme: the guard's claim is the list it is tested on" "$R" 'tests/fixtures/guard-denied.tsv'
lacks "readme: no claim that a whole family cannot get past the guard" "$R" 'get past it'
has "readme: says which agents the stop gate leaves alone" "$R" 'lists no file'
if printf "%s" "The guard is a sandbox." | sed "s/not a sandbox//Ig" | grep -Eiq sandbox; then pass "sandbox scan catches a planted violation"; else fail "sandbox scan catches a planted violation"; fi

for d in "$D"/skills/*/; do s=$(basename "$d"); has "readme names skill: $s" "$R" "\`$s\`"; done
named=$( { awk -F'|' '/^\| *(Extract|Design|Cut|Swarm|Verify|Reflect) *\|/{print $3}' "$D/README.md"
  awk '/^Supporting skills:/{f=1} f&&/^$/{exit} f' "$D/README.md"; } | grep -o '`[a-z][a-z-]*`' | tr -d '`' | sort -u)
[ -n "$named" ] && pass "skill extraction found names" || fail "skill extraction found names"
for s in $named; do [ -f "$D/skills/$s/SKILL.md" ] && pass "named skill exists: $s" || fail "named skill exists: $s"; done

a=$(readme_pairs); b=$(skill_pairs)
[ "$(printf '%s\n' "$a" | wc -l | tr -d ' ')" = 6 ] && pass "readme gave six stage rows" || fail "readme gave six stage rows" "$a"
[ "$(printf '%s\n' "$b" | wc -l | tr -d ' ')" = 6 ] && pass "using-hordev gave six stages" || fail "using-hordev gave six stages" "$b"
[ "$a" = "$b" ] && pass "stage|skills|model identical in both" || fail "stage|skills|model identical in both" "readme: $a | skill: $b"

has "readme: not a strict upgrade" "$R" 'not a strict upgrade'
has "readme: tells the reader when to use superpowers" "$R" 'Use superpowers'
lacks_re "readme: superpowers not disparaged (A)" "$R" 'superpowers[^.]*(inferior|worse|outdated|legacy|slower|heavier|obsolete|bloated)'
lacks_re "readme: superpowers not disparaged (B)" "$R" '(inferior|worse|outdated|legacy|slower|heavier|obsolete|bloated)[^.]*superpowers'
if printf '%s' 'superpowers is slower than hordev.' | grep -Eiq 'superpowers[^.]*(slower)'; then pass "disparage scan catches a planted violation"; else fail "disparage scan"; fi

REL=$(section CLAUDE.md '## Releasing')
has "claude: Releasing needs a major version" "$REL" 'major version'
has "claude: Releasing points at What 1.0 promises" "$REL" 'What 1.0 promises'
has_re "claude: Releasing says additive is minor" "$REL" 'minor'
lacks "claude: no 'is expected to ship'" "$C" 'is expected to ship'
has_re "claude: no per-harness adapters ship" "$C" 'no per-harness adapters?'
has_re "claude: Codex support deferred" "$C" 'Codex[^.]*deferred|deferred[^.]*Codex'
has "claude: names proposed-amendments at user level" "$C" '~/.claude/hordev/proposed-amendments.md'

for p in 'tests/run.sh' 'tests/*.test.sh' 'run-evals.sh' '--dry-run' 'evals/scenarios/' 'skill-anchors.txt' 'evals/live-hooks.sh'; do has "contributing mentions: $p" "$T" "$p"; done
lacks "contributing: no 'Runs both hooks'" "$T" 'Runs both hooks'
lacks "contributing: no 'no automated prose test'" "$T" 'no automated prose test'
[ -f "$D/evals/run-evals.sh" ] && [ -f "$D/evals/live-hooks.sh" ] && [ -f "$D/tests/skill-anchors.txt" ] && [ -d "$D/evals/scenarios" ] \
  && pass "contributing's paths exist" || fail "contributing's paths exist"

first=$(grep -m1 '^## ' "$D/CHANGELOG.md"); second=$(grep '^## ' "$D/CHANGELOG.md" | sed -n 2p)
printf '%s' "$first" | grep -Eq '^## 1\.0\.0 — [0-9]{4}-[0-9]{2}-[0-9]{2}$' && pass "changelog: first heading is 1.0.0 with a date" || fail "changelog: first heading is 1.0.0 with a date" "$first"
[ "$(grep -c '^## 1\.0\.0' "$D/CHANGELOG.md")" = 1 ] && pass "changelog: one 1.0.0 heading" || fail "changelog: one 1.0.0 heading"
[ "$(grep -Ec '^## 0\.(9\.0|8\.6)' "$D/CHANGELOG.md")" = 0 ] && pass "changelog: 0.9.0 and 0.8.6 headings gone" || fail "changelog: 0.9.0 and 0.8.6 headings gone"
printf '%s' "$second" | grep -q '^## 0\.8\.5' && pass "changelog: 0.8.5 follows 1.0.0" || fail "changelog: 0.8.5 follows 1.0.0" "$second"
E=$(awk '/^## /{n++} n==1' "$D/CHANGELOG.md" | tr '\n' ' ' | tr -s ' \t')
has "changelog entry credits @DTrejo" "$E" '@DTrejo'
has "changelog entry names PR #11" "$E" '#11'
has_re "changelog entry says 0.8.6 and 0.9.0 were never tagged" "$E" 'never (tagged|released)|not tagged'
for t in 0.8.6 0.9.0 check-dispatch.sh 'wave gate' 'stop gate' HORDEV_GUARD session-start.sh 'git worktree list' validate-run-log.sh \
  'evals/scenarios/' run-evals.sh skill-anchors.txt '1,600 words' unchecked-fact tdd-defect 'What 1.0 promises' check-ids.sh live-hooks.sh; do
  has "changelog entry mentions: $t" "$E" "$t"
done
for s in rapid-spec writing-tdds decomposing-for-hordes dispatching-hordes isolating-horde-workspaces reconciling-horde-output \
  racing-prototypes horde-qa debugging-in-a-horde using-hordev horde-status assumption-ledger improving-hordev; do
  has "changelog entry names skill: $s" "$E" "$s"
done
lacks "changelog entry: no claim that a whole family cannot get past the guard" "$E" 'get past it'
has "changelog entry: the entrypoint's old size as measured" "$E" '13,738'
has_re "changelog entry mentions open wave enforcement" "$E" 'open wave|wave is open'
has_re "changelog entry mentions explore and ship modes" "$E" 'explore.*ship|ship.*explore'
has_re "changelog entry says Codex support is deferred" "$E" 'Codex[^.]*(deferred|later release)|(deferred|later release)[^.]*Codex'

svg_pairs() { sed -n 's/.*class="model"[^>]*>/M /p; s/.*class="stage"[^>]*>/S /p; s/.*class="skill"[^>]*>/K /p' "$1" | sed 's/<[^>]*>//g' \
  | awk '$1=="M"{m=$2} $1=="S"{s=$2} $1=="K"{print s "|" $2 "|" m}'; }
table=$(readme_pairs | awk -F'|' '{split($2,k,","); print $1 "|" k[1] "|" $3}')
pic=$(svg_pairs "$D/assets/six-stage-run.svg")
has "readme shows the stage diagram" "$R" '](assets/six-stage-run.svg)'
[ ! -e "$D/assets/six-stage-run.webp" ] && pass "the outdated bitmap is gone" || fail "the outdated bitmap is gone"
[ "$(printf '%s\n' "$pic" | wc -l | tr -d ' ')" = 6 ] && pass "diagram gave six stages" || fail "diagram gave six stages" "$pic"
[ "$pic" = "$table" ] && pass "diagram and table agree" || fail "diagram and table agree" "diagram: $pic | table: $table"
for i in $(grep -o '](assets/[^)]*)' "$D/README.md" | tr -d '()]'); do [ -f "$D/$i" ] && pass "readme image exists: $i" || fail "readme image exists: $i"; done

for f in README.md CLAUDE.md CONTRIBUTING.md CHANGELOG.md; do
  hits=$(grep -nE '/Users/|~/src/' "$D/$f"); assert_empty "$f has no machine-specific path" "$hits"
done
for f in README.md CLAUDE.md CONTRIBUTING.md; do hits=$(grep -n '\.hordev/proposed-amendments' "$D/$f"); assert_empty "$f puts no proposals in a project" "$hits"; done
lacks "changelog 1.0.0 entry puts no proposals in a project" "$E" '.hordev/proposed-amendments'
pd=$(grep '"description"' "$D/.claude-plugin/plugin.json" | head -1 | sed 's/.*"description": *//')
md=$(grep '"description": "Skills' "$D/.claude-plugin/marketplace.json" | sed 's/.*"description": *//')
[ "$pd" = "$md" ] && pass "manifest descriptions agree" || fail "manifest descriptions agree"
has "readme keeps the manifest's tagline" "$R" 'trades interviewing for building'
finish
