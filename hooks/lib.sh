#!/usr/bin/env bash
# Shared by the hooks and by skills/dispatching-hordes/check-dispatch.sh.
# Source it; running it does nothing.
#
# Four things live here because a second copy of any of them drifts:
#   - reading a hook payload and writing JSON back
#   - resolving a path that may not exist yet
#   - the wave marker: which worktree has a wave out, and for which session
#   - the OUTPUT grammar of a dispatch prompt
#
# Depends on bash 3.2+ and POSIX tools only.

# Bytes, not letters: in a UTF-8 locale macOS awk and sort take many different names
# for equal, docs/日本語.md and docs/日本人.md among them.
export LC_ALL=C

# --- JSON -------------------------------------------------------------------

# json_escape <string>: the string as the inside of a JSON string literal. For
# short messages; Bash 3.2 takes seconds to substitute across a long one. Other
# control characters, which a path can hold, are dropped.
json_escape() {
  local s=$1
  s=${s//\\/\\\\}
  s=${s//\"/\\\"}
  s=${s//$'\t'/\\t}
  s=${s//$'\r'/\\r}
  s=${s//$'\n'/\\n}
  printf '%s' "${s//[$'\x01'-$'\x1f']/}"
}

# json_field <key> [<after>]: reads a payload on stdin, prints the first string
# value of "key", unescaped. With <after>, looks only past that key, which is
# how tool_input's file_path is told from a top-level field.
json_field() {
  awk -v key="$1" -v after="${2:-}" '
    { buf = (NR == 1 ? $0 : buf "\n" $0) }
    END {
      if (after != "") {
        i = index(buf, "\"" after "\"")
        if (i == 0) exit
        buf = substr(buf, i + length(after) + 2)
      }
      if (!match(buf, "\"" key "\"[[:space:]]*:[[:space:]]*\"")) exit
      buf = substr(buf, RSTART + RLENGTH)
      # Jump from one quote or backslash to the next. Walking the value one
      # character at a time is quadratic in a UTF-8 awk.
      while (match(buf, /["\\]/)) {
        c = substr(buf, RSTART, 1)
        out = out substr(buf, 1, RSTART - 1)
        if (c == "\"") { printf "%s", out; exit }
        e = substr(buf, RSTART + 1, 1)
        out = out (e == "n" ? "\n" : e == "t" ? "\t" : e == "r" ? "\r" : e)
        buf = substr(buf, RSTART + 2)
      }
    }
  '
}

# --- Paths ------------------------------------------------------------------

# real_path <path> [<base>]: <path> made absolute against <base>, with . and ..
# removed and symlinks resolved in whatever part of it exists. A payload can
# say /tmp/x where the worktree is known as /private/tmp/x.
real_path() {
  local p=$1 d rest=""
  case "$p" in /*) ;; *) p="${2:-$PWD}/$p" ;; esac
  # Through the environment, since awk -v stops at a newline and reads \b as a
  # character. Split on a regex, since macOS awk also splits "/" at a newline.
  p=$(P=$p awk 'BEGIN {
    n = split(ENVIRON["P"], part, /\//)
    for (i = 1; i <= n; i++) {
      if (part[i] == "" || part[i] == ".") continue
      if (part[i] == "..") { if (depth > 0) depth--; continue }
      kept[++depth] = part[i]
    }
    for (i = 1; i <= depth; i++) out = out "/" kept[i]
    print (out == "" ? "/" : out)
  }')
  d=$p
  while [ -n "$d" ] && [ ! -d "$d" ]; do
    rest="/${d##*/}$rest"
    d=${d%/*}
  done
  d=$(cd -P "${d:-/}" 2>/dev/null && pwd -P) || d=${p%"$rest"}
  p="${d%/}$rest"
  printf '%s\n' "${p:-/}"
}

# project_root <directory>: the main checkout <directory> belongs to. A linked
# worktree's .git is a file that names it, so this works wherever the worktree
# is kept and runs no git. With no .git above it, the path before
# /.claude/worktrees/, else <directory> itself.
project_root() {
  local d=${1%/} line
  while [ -n "$d" ]; do
    if [ -d "$d/.git" ]; then printf '%s\n' "$d"; return; fi
    if [ -f "$d/.git" ]; then
      IFS= read -r line < "$d/.git"
      line=${line#gitdir: }
      case "$line" in
        */.git/worktrees/*) real_path "${line%/.git/worktrees/*}" "$d" ;;
        *) printf '%s\n' "$d" ;;
      esac
      return
    fi
    case "$d" in */*) d=${d%/*} ;; *) break ;; esac
  done
  printf '%s\n' "${1%%/.claude/worktrees/*}"
}

# project_worktrees <main checkout>: every linked worktree git has registered
# there, one per line, read from .git. One whose directory is gone is listed too.
project_worktrees() {
  local g w
  for g in "$1"/.git/worktrees/*/gitdir; do
    [ -r "$g" ] || continue
    IFS= read -r w < "$g" || [ -n "$w" ] || continue
    case "$w" in /*) ;; *) w="${g%/gitdir}/$w" ;; esac
    printf '%s\n' "${w%/.git}"
  done
}

# --- The wave marker --------------------------------------------------------
#
# <worktree>/.hordev/dispatch/.active exists while a wave is out:
#
#   session 2382e98f-8c20-47c2-a134-737cf6be1a87
#   prompt widget.md
#   prompt gadget.md
#
# check-dispatch.sh writes it when a wave opens and removes it when the wave
# closes, and the hooks do nothing without it. It names the session so a marker
# left by a run that crashed cannot touch the next session in that checkout, and
# the prompts so ones left in the folder by earlier waves are not part of this
# one. "session -" means the id was not available, and matches any session.

WAVE_MARKER=.hordev/dispatch/.active

# wave_is_open <dir> <session>: exit 0 when <dir> has a wave out for <session>.
wave_is_open() {
  local key value
  [ -r "$1/$WAVE_MARKER" ] || return 1
  while read -r key value; do
    [ "$key" = session ] || continue
    [ "$value" = - ] || [ "$value" = "$2" ]
    return
  done < "$1/$WAVE_MARKER"
  return 1
}

# wave_root <absolute path> <session>: the nearest directory at or above <path>
# with a wave out for <session>.
wave_root() {
  local d=${1%/}
  while [ -n "$d" ]; do
    if wave_is_open "$d" "$2"; then printf '%s\n' "$d"; return 0; fi
    case "$d" in */*) d=${d%/*} ;; *) return 1 ;; esac
  done
  return 1
}

# wave_roots <absolute cwd> <session>: every worktree this session has a wave
# out in, whether the session sits inside it, in the main checkout, or in
# another worktree of the same project.
wave_roots() {
  local d w
  {
    wave_root "$1" "$2"
    d=${1%%/.claude/worktrees/*}
    while [ -n "$d" ]; do
      for w in "$d"/.claude/worktrees/*/; do
        w=${w%/}
        if wave_is_open "$w" "$2"; then printf '%s\n' "$w"; fi
      done
      case "$d" in */*) d=${d%/*} ;; *) break ;; esac
    done
    d=$(project_root "$1")
    project_worktrees "$d" | while IFS= read -r w; do
      if wave_is_open "$w" "$2"; then real_path "$w"; fi
    done
  } | sort -u
}

# wave_surfaces <worktree>: every pattern the open wave's prompts declare.
wave_surfaces() {
  local key name
  [ -r "$1/$WAVE_MARKER" ] || return 0
  while read -r key name; do
    [ "$key" = prompt ] || continue
    [ -r "$1/.hordev/dispatch/$name" ] || continue
    dispatch_surfaces "$1" "$1/.hordev/dispatch/$name"
  done < "$1/$WAVE_MARKER" | awk -F '\t' '$1 == "path" { print $2 }'
}

# --- The OUTPUT grammar -----------------------------------------------------
#
#   OUTPUT — your entire write surface:
#   - src/widget.ts
#   - test/widget.test.ts — new file
#   - admin/**
#   Touch nothing else.
#
# The block is a line starting with OUTPUT and the bullets under it. Each bullet
# is one path or glob, relative to the worktree or absolute inside it, then
# optionally a note after " — ", " -- ", " (" or " #". A path with spaces or
# commas goes in backticks. * stays within a directory, ** crosses them, ? is any
# one character but /, and a trailing / means everything below.
#
# Blank lines and indented lines (a wrapped note) stay inside the block. A heading
# ends it: a line that starts with #, **, --- or two capitals. Any other line ends
# it too, and then a bullet that gives a path before the next heading is an error,
# because it may be a surface that slipped out of the block. Past such a line, one
# that ends in a colon counts as a heading. A path in a bullet under a later heading
# is not a surface; it is reported as "other", and the gate prints it.
#
# 1.x reads every prompt that 1.0 accepts the same way, so a form that could not
# mean what it says (a quoted path, {a,b}, a nested bullet), or that no file can
# match (src/a.ts:12, src//a.ts), is refused, not guessed. A character refused here
# that is in a real name is written as ?.
#
# The gate and the hooks read prompts through this one parser, so a prompt the
# gate accepts is one the hooks read the same way. Two real runs' prompts listed
# several files per bullet, put prose after paths, and pointed into other
# worktrees; a guard guessing at those denied agents the files they owned.

# dispatch_surfaces <worktree> <prompt.md>: one line per finding, tab-separated.
#   path   <pattern relative to the worktree>  <line>
#   bad    <line, or 0 for the whole prompt>   <reason>
#   other  <path named after the block>        <line>
dispatch_surfaces() {
  WT=${1%/} REAL=$(real_path "$1") awk '
    BEGIN { wt = ENVIRON["WT"]; real = ENVIRON["REAL"] }
    function trim(s) { sub(/^[[:space:]]+/, "", s); sub(/[[:space:]]+$/, "", s); return s }
    function bad(line, why) { printf "bad\t%d\t%s\n", line, why; problems++ }
    function cut_at(t, mark,    i) { i = index(t, mark); if (i > 0 && i < cut) cut = i }

    function is_note(s) { return s ~ /^(—|--|\(|#)/ }
    function has_path(w) { return w ~ /\// || w ~ /[.][A-Za-z0-9]+$/ }
    # names_more: whether a note goes on to a second path, as in "(new), src/b.ts (new)"
    # or "— and src/b.ts". One that only mentions a path, "(was src/old.ts)", does not.
    function names_more(note) {
      if (!sub(/^\([^)]*\)[[:space:]]*([,;&+]|and[[:space:]]|plus[[:space:]])[[:space:]]*(and[[:space:]]+)?/, "", note) &&
          !sub(/^(—|--|\(|#)[[:space:]]*([&+]|and[[:space:]]|plus[[:space:]])[[:space:]]*/, "", note)) return 0
      sub(/^`/, "", note); sub(/[[:space:],`)].*/, "", note)
      return note ~ /[^0-9]\/|[.][A-Za-z][A-Za-z0-9]*$/
    }

    # bare_path: a line with no bullet that is a path, or a path and a note.
    function bare_path(t,    w, rest, numbered) {
      numbered = sub(/^([0-9]+[.)]|[+]|•)[[:space:]]+/, "", t)
      w = t; sub(/[[:space:]].*/, "", w)
      rest = trim(substr(t, length(w) + 1))
      return has_path(w) && (numbered || rest == "" || is_note(rest))
    }
    # gives_path: whether a bullet names a path first, where others hold a sentence.
    function gives_path(t,    w, rest) {
      w = t
      if (sub(/^`/, "", w)) { sub(/`.*/, "", w); rest = trim(substr(t, length(w) + 3)) }
      else { sub(/[[:space:],].*/, "", w); rest = trim(substr(t, length(w) + 1)) }
      return has_path(w) || (w !~ /[[:space:]]/ && (rest == "" || is_note(rest)))
    }

    # other_path: the file or folder that a bullet outside the block starts with, or
    # nothing. Words such as and/or, 12/12 and a command in backticks are not paths.
    function other_path(t,    w, ext) {
      ext = "[.][A-Za-z][A-Za-z0-9]+$"
      w = t
      if (sub(/^`/, "", w)) {
        sub(/`.*/, "", w)
        if (w ~ /[[:space:]]/ ? (w !~ /^[^[:space:]]*\// || w !~ ext || w ~ / -/) : (w !~ /\// && w !~ ext)) return ""
      } else {
        sub(/[[:space:],].*/, "", w)
        sub(/[:;.]+$/, "", w)
        if (w !~ ext && w !~ /[^\/]\/$/) return ""
      }
      sub(/^(\.\/)+/, "", w)
      if (index(w, wt "/") == 1) w = substr(w, length(wt) + 2)
      else if (index(w, real "/") == 1) w = substr(w, length(real) + 2)
      return w
    }

    function parse(t,    rest, p, i) {
      if (substr(t, 1, 1) == "`") {
        p = substr(t, 2)
        i = index(p, "`")
        if (i == 0) { bad(NR, "unclosed backtick: " t); return }
        rest = trim(substr(p, i + 1))
        p = substr(p, 1, i - 1)
        if ((rest != "" && !is_note(rest)) || names_more(rest)) {
          bad(NR, "one path per bullet, with any note after an em dash: " t)
          return
        }
        noted = (rest != "")
      } else {
        cut = length(t) + 1
        cut_at(t, " — "); cut_at(t, " -- "); cut_at(t, " ("); cut_at(t, " #")
        p = trim(substr(t, 1, cut - 1))
        noted = (cut <= length(t))
        if (p ~ /[[:space:],]/ || names_more(trim(substr(t, cut)))) {
          bad(NR, "one path per bullet, with any note after an em dash" \
            (p ~ /^[^,]*\/[^,\/]*[[:space:]][^,\/]*[.][A-Za-z0-9]+$/ ? "; a path that holds a space goes in backticks: " : ": ") t)
          return
        }
      }
      if (p ~ /^([Nn]one|NONE|[Nn]othing|[Nn]\/[Aa])$/) {
        bad(NR, "a task that writes nothing stays out of the wave; leave its prompt out: " t)
        return
      }
      # Also refused, since no file could match it. By line: marks and variables; an
      # exclusion, an import alias, a Markdown link, a shell pattern, a note in
      # parentheses; curly quotes, "..." for a whole folder, bold; and something stuck to
      # an extension, where the last two are any of — … → ✓ and a no-break space.
      if (p ~ /["<>|;:\\]|^\047|^~|^[$][{A-Z]|^[$%][^\/]*\/|[{][^}]*,|[^.][.]$/ ||
          p ~ /^!|^@\/|\]\(|[*?+@!][(]|[.][A-Za-z][A-Za-z0-9]*[[:space:]]*[(][^)]*[)]$/ ||
          p ~ /“|”|^‘|…|(^|\/)\.\.\.(\/|$)|^[*][*][^*\/].*[^*\/][*][*]$/ ||
          p ~ /[.][A-Za-z][A-Za-z0-9]*([#@]|\342[\200-\237]|\302\240)/) {
        bad(NR, "not a path as it is on disk; write each path out, with nothing added to it such as quotes or :line: " t)
        return
      }
      sub(/^(\.\/+)+/, "", p)
      if (substr(p, 1, 1) == "/") {
        if (wt != "" && index(p, wt "/") == 1) p = substr(p, length(wt) + 2)
        else if (index(p, real "/") == 1) p = substr(p, length(real) + 2)
        else { bad(NR, "absolute path outside this worktree: " p); return }
      }
      if (p == "" || p == ".") { bad(NR, "bullet names no path: " t); return }
      if (("/" p) ~ /\/\.?\//) { bad(NR, "not a path as it is on disk; it has an empty or . segment: " t); return }
      if (("/" p "/") ~ /\/\.\.\//) { bad(NR, "path climbs out with ..: " p); return }
      if (substr(p, length(p)) == "/") p = p "**"
      printf "path\t%s\t%d\n", p, NR
      bullets++
    }

    /^OUTPUT([[:space:]:]|—|--|$)/ {
      blocks++
      if (blocks == 2) bad(NR, "second OUTPUT block; a prompt has one write surface")
      state = 1
      t = $0
      sub(/^OUTPUT[[:space:]]*(:|—|--)?[[:space:]]*/, "", t)
      w = t; sub(/[[:space:],].*/, "", w)
      if (w !~ /^\(/ && has_path(w)) bad(NR, "a path needs a - bullet of its own: " trim($0))
      next
    }
    !blocks && !near && toupper($0) ~ /^[[:space:]#*_>-]*OUTPUT[[:space:]*_:]*((—|--|\().*)?$/ { near = NR; nearly = trim($0) }
    !blocks || /^[[:space:]]*$/ { next }
    # state: 1 before the first bullet, 2 after it, 3 once a sentence has ended the
    # block, 0 under a later heading.
    /^[[:space:]]*[-*][[:space:]]+/ {
      t = $0
      match(t, /[-*]/); depth = RSTART
      sub(/^[[:space:]]*[-*][[:space:]]+/, "", t)
      t = trim(t)
      if (state == 0) {
        if ((w = other_path(t)) != "") printf "other\t%s\t%d\n", w, NR
        next
      }
      if (state == 3) {
        if (gives_path(t) && !late++)
          bad(NR, "bullet after the OUTPUT block, which ended at " ended ". A file this agent may write goes in the list directly under OUTPUT, any other under a heading: " t)
        next
      }
      if (state == 1) level = depth
      state = 2
      if (depth > level) bad(NR, "a bullet under a bullet; write each path in full, at one level: " t)
      else parse(t)
      next
    }
    !state { next }
    /^(#|[*][*]|---|[A-Z][A-Z])/ || (state == 3 && /:[[:space:]]*$/) {
      if (state == 1) { label = NR; labelled = trim($0) }
      state = 0; next
    }
    state < 3 && bare_path(trim($0)) && !(noted && /^[[:space:]]/) {
      bad(NR, "a path needs a - bullet of its own: " trim($0))
      next
    }
    /^[[:space:]]/ { next }
    { if (state != 3) ended = "line " NR " (" trim($0) ")"; state = 3 }

    END {
      if (near && !blocks) bad(near, "the block opens with the bare word OUTPUT at the start of a line; this does not open one: " nearly)
      else if (!blocks) bad(0, "no OUTPUT block")
      else if (!bullets && !problems && label)
        bad(label, "a heading, so it ended the OUTPUT block before any path; list the paths directly under OUTPUT: " labelled)
      else if (!bullets && !problems)
        bad(0, "OUTPUT block lists no paths; give each its own - bullet, or leave a task that writes nothing out of the wave")
    }
  ' "$2"
}

# The awk function to_re, for the programs that match patterns: the regular
# expression for one pattern. Brackets and parentheses are literal:
# app/[id]/page.tsx is a route, not a character class.
PATTERN_AWK='
    function to_re(g,    re, i, c) {
      re = "^"
      for (i = 1; i <= length(g); i++) {
        c = substr(g, i, 1)
        if (c == "*") {
          if (substr(g, i + 1, 1) == "*") {
            i++
            if (substr(g, i + 1, 1) == "/") { i++; re = re "(.*/)?" }
            else re = re ".*"
          } else re = re "[^/]*"
        } else if (c == "?") re = re "([^/]|[\300-\377][\200-\277]+)"   # any UTF-8 character
        else if (index(".+()[]{}^$|\\", c) > 0) re = re "\\" c
        else re = re c
      }
      return re "$"
    }
'

# path_matches_surfaces <path relative to the worktree>: reads patterns on
# stdin, one per line. Exit 0 when one covers the path.
path_matches_surfaces() {
  TARGET=$1 awk "$PATTERN_AWK"'
    BEGIN { target = ENVIRON["TARGET"] }
    found || $0 == "" { next }   # read on: the writer fails if this one stops early
    $0 == target || target ~ to_re($0) { found = 1 }
    END { exit !found }
  '
}
