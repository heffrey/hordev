#!/usr/bin/env bash
# Deterministic guard for hordev subagents (PreToolUse).
#
# Prose rules for subagents failed at three mechanical boundaries: a subagent
# running a git command that writes (it corrupts the index and stash list that
# every agent shares), calling EnterWorktree (it moves the session's isolation
# pin for every sibling), and editing a file outside the OUTPUT surface its wave
# owns.
#
# The guard acts only while a wave is open for the subagent's session (the
# marker is described in lib.sh). It is silent for the main session, for a
# session with no wave, and when HORDEV_GUARD=off.
#
# Known gaps (HV-003): a file that another agent in the same wave owns, because
# the payload does not say which agent it is (HV-004); aliases; git that another
# program starts, such as a script, make or gh; git held in a variable; a heredoc
# or a pipe into a shell; env -S; files written through Bash. The guard does not
# follow cd, so git that writes is refused in a scratch repository too.
#
# Depends on bash 3.2 and POSIX tools only.
set -uo pipefail

[ "${HORDEV_GUARD:-}" = off ] && exit 0

input=$(cat 2>/dev/null || true)
[ -n "$input" ] || exit 0
case "$input" in *'"agent_id"'*) ;; *) exit 0 ;; esac

. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib.sh" 2>/dev/null || exit 0

field() { printf '%s' "$input" | json_field "$@"; }

deny() {   # deny <reason>: one line of JSON, nothing else
  printf '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":"%s"}}\n' \
    "$(json_escape "hordev: $1")"
  exit 0
}

# git_writes: reads one Bash command on stdin and prints the first git subcommand
# it would refuse, or nothing. The command is read the way a shell reads it:
# words and quotes, $(...), backticks, process substitution, comments, heredoc
# bodies, and the strings given to bash -c, sh -c, zsh -c, eval, trap and
# find -exec. tests/fixtures/guard-denied.tsv holds every form it is known to read.
#
# Each frame is one level of nesting (the top level, a $(...), a backtick, an
# arithmetic $((...)), the body of an unquoted heredoc). MODE is the quote state of
# a frame. A command is judged when it ends. Strings to re-read, and the bodies of
# heredocs that may hold a substitution, are queued and read after the text.
git_writes() {
  awk '
    function push(t) {
      sp++; FT[sp] = t; MODE[sp] = ""; NW[sp] = 0; WB[sp] = ""; IW[sp] = 0; SK[sp] = 0; FP[sp] = 0
    }
    function pop() { sp-- }
    function add_char(f, c) { WB[f] = WB[f] c; IW[f] = 1 }
    function add_word(f, w) {
      if (NW[f] == 0 && index(KW, " " w " ")) return
      if (NW[f] == 0 && w == "function") { SK[f] = 1; return }   # its name is not a command
      NW[f]++; CW[f, NW[f]] = w
    }
    function flush_word(f,   w) {
      if (!IW[f]) return
      w = WB[f]; WB[f] = ""; IW[f] = 0
      if (SK[f]) { SK[f] = 0; return }
      add_word(f, w)
    }
    function queue(t) { QN++; QT[QN] = t; QH[QN] = 0 }
    function in_list(x, L) { return x != "" && index(L, " " x " ") > 0 }
    function pre(x, p) { return substr(x, 1, length(p)) == p }
    function any_arg(f, j, n, L,   k) {
      for (k = j + 1; k <= n; k++) if (in_list(CW[f, k], L)) return 1
      return 0
    }
    # dry_run: --dry-run, or an n among the short options. After a letter in vals the
    # rest of the word is its value, as in git clean -enode_modules.
    function dry_run(f, j, n, vals,   k, i, c, w) {
      for (k = j + 1; k <= n; k++) {
        w = CW[f, k]
        if (w == "--dry-run") return 1
        if (w == "--") return 0
        if (w !~ /^-[^-]/) continue
        for (i = 2; i <= length(w); i++) {
          c = substr(w, i, 1)
          if (c == "n") return 1
          if (index(vals, c)) break
        }
      }
      return 0
    }
    # opt_words: how many words option w of wrapper b takes. Short options come in
    # groups, and only the last of one can take the next word: sudo -Hu root. A letter
    # in STUCK takes the rest of its own word, and never the next: git commit -Skey.
    function opt_words(b, w,   k, c) {
      if (w ~ /^--/) return in_list(w, LONGVAL[b]) ? 2 : 1
      for (k = 2; k <= length(w); k++) {
        c = substr(w, k, 1)
        if (index(STUCK[b], c)) return 1
        if (index(SHORTVAL[b], c)) return (k == length(w)) ? 2 : 1
      }
      return 1
    }
    function skip_wrapper(f, i, b, n,   w, timed) {
      i++
      while (i <= n) {
        w = CW[f, i]
        if (w ~ /^[A-Za-z_][A-Za-z0-9_]*=/) { i++; continue }
        if (w ~ /^-/) { i += opt_words(b, w); continue }
        if ((b == "timeout" || b == "gtimeout") && !timed++) { i++; continue }   # the duration, which may be $T
        break
      }
      # time is a keyword, so { or ! may follow it.
      while (b == "time" && i <= n && index(KW, " " CW[f, i] " ")) i++
      return i
    }
    # commit_dry: --dry-run or a status format, which implies it. After -m the same
    # words are the message.
    function commit_dry(f, j, n,   k, w) {
      for (k = j + 1; k <= n; k++) {
        w = CW[f, k]
        if (w == "--") return 0
        if (in_list(w, " --dry-run --short --porcelain --long ")) return 1
        if (w ~ /^-/) k += opt_words("commit", w) - 1
      }
      return 0
    }
    # config_reads: one key, or a form that only reads.
    function config_reads(f, j, n,   k, w, pos, first) {
      for (k = j + 1; k <= n; k++) {
        w = CW[f, k]
        if (pre(w, "--get") || w == "--list" || w ~ /^-z?l/) return 1
        if (in_list(w, " --add --replace-all --unset --unset-all --rename-section --remove-section --edit -e ")) return 0
        if (in_list(w, " -f --file --blob --type --default --comment ")) { k++; continue }
        if (w ~ /^-/) continue
        if (++pos == 1) first = w
      }
      if (first == "get" || first == "list") return 1
      return pos == 1 && first != "edit"
    }
    # fetch_writes: a refspec after the remote that names a local branch. Git takes a
    # bare name for one, and writes refs/pr/1 or tags/x where they say.
    function fetch_writes(f, j, n,   k, w, pos, i) {
      for (k = j + 1; k <= n; k++) {
        w = CW[f, k]
        if (in_list(w, " --depth --deepen --shallow-since --shallow-exclude --refmap --negotiation-tip --filter --upload-pack --server-option -o -j --jobs ")) { k++; continue }
        if (w ~ /^-/ || ++pos == 1) continue
        i = index(w, ":")
        if (!i || i == length(w)) continue
        w = substr(w, i + 1)
        if (pre(w, "refs/") ? w ~ /^refs\/(heads\/|[*])/ : w !~ /^(tags|remotes)\//) return 1
      }
      return 0
    }
    # ref_writes: git branch and git tag. An option that writes settles it, wherever it
    # stands; otherwise a name creates something, unless an option asks for a list.
    function ref_writes(f, j, n, wshort, wlong, lshort, llong,   k, w, o, cnt, list) {
      for (k = j + 1; k <= n; k++) {
        w = CW[f, k]
        if (w ~ /^--/) {
          o = w; sub(/=.*/, "", o)
          if (in_list(o, wlong)) return 1
          if (in_list(o, llong)) list = 1
          if (in_list(w, " --sort --format --points-at ")) k++
        } else if (w ~ /^-./) {
          if (w ~ ("[" wshort "]")) return 1
          if (w ~ ("[" lshort "]")) list = 1
        } else cnt++
      }
      return cnt > 0 && !list
    }
    function names(f, j, n,   k, cnt) {
      for (k = j + 1; k <= n; k++) if (CW[f, k] !~ /^-/) cnt++
      return cnt + 0
    }
    # git_denied: whether the subcommand at CW[f, j], with arguments up to n, writes.
    function git_denied(f, j, n,   s, a1, a2, cnt) {
      s = CW[f, j]
      a1 = (j + 1 <= n) ? CW[f, j + 1] : ""
      a2 = (j + 2 <= n) ? CW[f, j + 2] : ""
      cnt = n - j
      if (a1 == "--help" || (a1 == "-h" && cnt == 1)) return 0
      if (in_list(s, " add mv prune push reflog rm ") && dry_run(f, j, n, s == "push" ? "o" : "")) return 0
      if (a1 == "prune" && in_list(s, " notes remote worktree ") && dry_run(f, j, n, "")) return 0
      if (in_list(s, " fetch pull ") && any_arg(f, j, n, " --dry-run ")) return 0   # -n means something else
      if (s == "commit") return !commit_dry(f, j, n)
      if (a1 ~ /^--show-current-patch/) return 0   # of am and rebase
      if (s == "mergetool" && a1 == "--tool-help") return 0
      if (in_list(s, DENY)) return 1
      if (!in_list(s, COND)) return 0
      if (s == "stash") return !(a1 == "list" || a1 == "show")
      if (s == "worktree") return a1 != "list"
      if (s == "branch") return ref_writes(f, j, n, "dDmMcCftu", \
        " --delete --move --copy --force --track --edit-description --set-upstream-to --unset-upstream ", \
        "alr", " --all --list --remotes --contains --no-contains --merged --no-merged --points-at ")
      if (s == "tag") return ref_writes(f, j, n, "asufmdFe", \
        " --annotate --sign --local-user --force --message --file --edit --delete ", \
        "lnv", " --list --verify --contains --no-contains --merged --no-merged --points-at ")
      if (s == "remote") {
        if (a1 == "-v" || a1 == "--verbose") { a1 = a2; cnt-- }
        return cnt > 0 && !in_list(a1, " show get-url update ")
      }
      if (s == "config") return !config_reads(f, j, n)
      if (s == "fetch") return fetch_writes(f, j, n)
      if (s == "sparse-checkout") return a1 != "list"
      if (s == "symbolic-ref") return any_arg(f, j, n, " -d --delete -m ") || names(f, j, n) > 1
      if (s == "replace") return cnt > 0 && !(a1 == "-l" || a1 == "--list")
      if (s == "submodule") {
        if (a1 == "-q" || a1 == "--quiet") { a1 = a2; cnt-- }
        return cnt > 0 && !(a1 == "status" || a1 == "summary")
      }
      if (s == "apply") return !any_arg(f, j, n, " --check --stat --numstat --summary ")
      if (s == "clean") return !dry_run(f, j, n, "e")
      if (s == "reflog") return in_list(a1, " delete drop expire write ")
      if (s == "lfs") {
        if (a1 == "migrate" && a2 == "info") return 0
        return in_list(a1, " checkout migrate prune pull push ") && !any_arg(f, j, n, a1 == "prune" ? " --dry-run -d " : " --dry-run ")
      }
      if (s == "notes") return cnt > 0 && !(a1 == "list" || a1 == "show")
      if (s == "bisect") return !in_list(a1, " log terms ")
      return 0
    }
    function end_command(f,   n) {
      n = NW[f]; NW[f] = 0; SK[f] = 0
      judge(f, 1, n)
    }
    # judge: the command in words i to n of a frame. Stops the program when it writes.
    function judge(f, i, n,   b, j, s, k) {
      while (i <= n && CW[f, i] ~ /^[A-Za-z_][A-Za-z0-9_]*=/) i++
      while (i <= n) {
        b = CW[f, i]; sub(/^.*\//, "", b)
        if (!in_list(b, WRAP)) break
        i = skip_wrapper(f, i, b, n)
      }
      if (i > n) return
      b = CW[f, i]; sub(/^.*\//, "", b)
      if (b == "git") {
        j = i + 1
        while (j <= n && CW[f, j] ~ /^-/) {
          if (in_list(CW[f, j], " --help -h --version -v ")) return
          if (in_list(CW[f, j], " -C -c --git-dir --work-tree --namespace ")) j += 2
          else j++
        }
        if (j <= n && git_denied(f, j, n)) { print CW[f, j]; found = 1; exit }
      } else if (in_list(b, " bash sh zsh dash ksh ")) {
        # With -c anywhere among the options, the first word that is not an option is
        # the command. -o, -O and --rcfile take a value.
        k = 0
        for (j = i + 1; j <= n; j++) {
          s = CW[f, j]
          if (s == "-" || s == "--") { j++; break }
          if (s == "--rcfile" || s == "--init-file") { j++; continue }
          if (s ~ /^--/) continue
          if (s !~ /^[-+]/) break
          if (s ~ /^-.*c/) k = 1
          if (s ~ /[oO]/) j++
        }
        if (k && j <= n) queue(CW[f, j])
      } else if (b == "eval") {
        s = ""
        for (j = i + 1; j <= n; j++) s = s (j > i + 1 ? " " : "") CW[f, j]
        queue(s)
      } else if (b == "trap") {
        j = (CW[f, i + 1] == "--") ? i + 2 : i + 1
        if (j <= n) queue(CW[f, j])
      } else if (b == "find") {
        for (j = i + 1; j <= n; j++) {
          if (!in_list(CW[f, j], " -exec -execdir -ok -okdir ")) continue
          for (k = j + 1; k <= n && CW[f, k] != ";" && CW[f, k] != "+"; k++) {}
          judge(f, j + 1, k - 1); j = k
        }
      }
    }
    function line_end(   f) {
      f = sp
      if (JOINED) { JOINED = 0; return }
      if (MODE[f] != "") { WB[f] = WB[f] "\n"; IW[f] = 1; return }
      if (FT[f] == "A" || FT[f] == "H") return
      flush_word(f); end_command(f)
    }
    function eot(   ) {
      while (HD_N > 0) end_heredoc()
      while (sp >= 1) {
        flush_word(sp); end_command(sp)
        if (sp == 1) break
        pop()
      }
    }
    function read_word(   out, c, q) {
      out = ""; QUOTED = 0
      while (POS <= LN) {
        c = substr(LINE, POS, 1)
        if (c == " " || c == "\t" || c == ";" || c == "&" || c == "|" || c == "<" || c == ">" || c == "(" || c == ")") break
        if (c == "\047" || c == "\"" || c == "\\") QUOTED = 1
        if (c == "\047" || c == "\"") {
          q = c; POS++
          while (POS <= LN && substr(LINE, POS, 1) != q) { out = out substr(LINE, POS, 1); POS++ }
          POS++
          continue
        }
        if (c == "\\") { POS++; c = substr(LINE, POS, 1) }
        out = out c; POS++
      }
      return out
    }
    function in_sq(   f, c) {
      f = sp; c = substr(LINE, POS, 1)
      if (c == "\047") MODE[f] = ""; else WB[f] = WB[f] c
      POS++
    }
    function in_q(   f, c) {
      f = sp; c = substr(LINE, POS, 1)
      if (c == "\\") { if (POS < LN) add_char(f, substr(LINE, POS + 1, 1)); POS += 2; return }
      if (c == "\047") MODE[f] = ""; else add_char(f, c)
      POS++
    }
    function in_dq(   f, c, d) {
      f = sp; c = substr(LINE, POS, 1); d = substr(LINE, POS + 1, 1)
      if (c == "\\") {
        if (POS == LN) { JOINED = 1; POS++; return }
        if (index("\"\\$`", d) > 0) add_char(f, d)
        else { add_char(f, c); add_char(f, d) }
        POS += 2; return
      }
      if (c == "\"") { MODE[f] = ""; POS++; return }
      if (substitution(c, d)) return
      add_char(f, c); POS++
    }
    # substitution: opens the frame when one starts here: $((...)), $(...) or a backtick.
    function substitution(c, d) {
      if (c == "`") { POS++; push("B"); return 1 }
      if (c != "$" || d != "(") return 0
      if (substr(LINE, POS + 2, 1) == "(") { POS += 3; push("A") }
      else { POS += 2; push("C") }
      return 1
    }
    # in_heredoc: in the body of an unquoted heredoc only a substitution means anything.
    function in_heredoc(   c) {
      if (!match(substr(LINE, POS), /[\\$`]/)) { POS = LN + 1; return }
      POS += RSTART - 1
      c = substr(LINE, POS, 1)
      if (c == "\\") { POS += 2; return }
      if (!substitution(c, substr(LINE, POS + 1, 1))) POS++
    }
    function in_arith(   f, c, d) {
      f = sp; c = substr(LINE, POS, 1); d = substr(LINE, POS + 1, 1)
      if (substitution(c, d)) return
      if (c == "(") { FP[f]++; POS++; return }
      if (c == ")") {
        if (FP[f] > 0) { FP[f]--; POS++; return }
        pop()
        POS += (d == ")") ? 2 : 1
        return
      }
      POS++
    }
    function in_cmd(   f, c, d, e) {
      f = sp; c = substr(LINE, POS, 1); d = substr(LINE, POS + 1, 1)
      if (FT[f] == "B" && c == "`") { flush_word(f); end_command(f); pop(); POS++; return }
      if (c == "\\") {
        if (POS == LN) { JOINED = 1; POS++; return }
        add_char(f, d); POS += 2; return
      }
      if (c == "\047") { IW[f] = 1; MODE[f] = "S"; POS++; return }
      if (c == "\"") { IW[f] = 1; MODE[f] = "D"; POS++; return }
      if (c == "$" && d == "\047") { IW[f] = 1; MODE[f] = "Q"; POS += 2; return }
      if (substitution(c, d)) { IW[f] = 1; return }
      if (c == "#" && !IW[f]) { POS = LN + 1; return }
      if (c == " " || c == "\t") { flush_word(f); POS++; return }
      if (c == ";") { flush_word(f); end_command(f); POS++; return }
      if (c == "&") {
        flush_word(f)
        if (d == ">") { POS++; return }
        end_command(f); POS += (d == "&") ? 2 : 1; return
      }
      if (c == "|") { flush_word(f); end_command(f); POS += (d == "|" || d == "&") ? 2 : 1; return }
      if (c == "(") { flush_word(f); end_command(f); if (FT[f] == "C") FP[f]++; POS++; return }
      if (c == ")") {
        flush_word(f); end_command(f)
        if (FT[f] == "C") { if (FP[f] > 0) FP[f]--; else pop() }
        POS++; return
      }
      if (c == "<" || c == ">") {
        if (d == "(") { flush_word(f); end_command(f); POS += 2; push("C"); return }
        if (IW[f] && WB[f] ~ /^[0-9]+$/) { IW[f] = 0; WB[f] = "" }
        flush_word(f)
        if (c == "<" && d == "<") {
          if (substr(LINE, POS + 2, 1) == "<") { SK[f] = 1; POS += 3; return }
          POS += 2
          HDSTRIP = 0
          if (substr(LINE, POS, 1) == "-") { HDSTRIP = 1; POS++ }
          while (substr(LINE, POS, 1) == " " || substr(LINE, POS, 1) == "\t") POS++
          HD_N++; HD_DELIM[HD_N] = read_word(); HD_STRIP[HD_N] = HDSTRIP; HD_RAW[HD_N] = QUOTED
          return
        }
        POS++
        e = substr(LINE, POS, 1)
        if (e == ">" || e == "|" || e == "&") POS++
        SK[f] = 1
        return
      }
      add_char(f, c); POS++
    }
    function step(   f, m) {
      f = sp; m = MODE[f]
      if (m == "S") in_sq()
      else if (m == "D") in_dq()
      else if (m == "Q") in_q()
      else if (FT[f] == "A") in_arith()
      else if (FT[f] == "H") in_heredoc()
      else in_cmd()
    }
    # end_heredoc: the first open heredoc is over. Its body is queued when it is not
    # quoted and may hold a substitution.
    function end_heredoc(   k) {
      if (HD_HOT) { QN++; QH[QN] = HD_FROM + 1; QT[QN] = HLN }
      HD_HOT = 0; HD_FROM = HLN
      for (k = 1; k < HD_N; k++) { HD_DELIM[k] = HD_DELIM[k + 1]; HD_STRIP[k] = HD_STRIP[k + 1]; HD_RAW[k] = HD_RAW[k + 1] }
      HD_N--
    }
    function feed(s,   t) {
      if (HD_N > 0) {
        t = s
        if (HD_STRIP[1]) sub(/^\t+/, "", t)
        if (t == HD_DELIM[1]) end_heredoc()
        else if (!HD_RAW[1]) {
          HL[++HLN] = t
          if (t ~ /`|[$][(]/) HD_HOT = 1
        }
        return
      }
      LINE = s; LN = length(s); POS = 1
      while (POS <= LN) step()
      line_end()
    }
    function reset_state(t) { sp = 0; push(t); HD_N = 0; HD_HOT = 0; HD_FROM = HLN; JOINED = 0 }
    BEGIN {
      KW = " { ! then do else elif if while until coproc "
      DENY = " add am checkout checkout-index cherry-pick commit fast-import filter-branch filter-repo gc maintenance merge mergetool mv pack-refs prune prune-packed pull push read-tree rebase repack reset restore revert rm stage subtree switch update-index update-ref "
      COND = " stash worktree branch tag remote config submodule apply clean reflog notes bisect fetch sparse-checkout symbolic-ref replace lfs "
      WRAP = " sudo env command time nohup nice exec timeout gtimeout xargs "
      # The options of a wrapper that take a value: letters, then long names.
      SHORTVAL["sudo"] = "ughpCDRTUrt"
      LONGVAL["sudo"] = " --user --group --host --prompt --close-from --chdir --chroot --command-timeout --other-user --role --type "
      SHORTVAL["env"] = "uC"; LONGVAL["env"] = " --unset --chdir "
      SHORTVAL["nice"] = "n"; LONGVAL["nice"] = " --adjustment "
      SHORTVAL["timeout"] = SHORTVAL["gtimeout"] = "sk"
      LONGVAL["timeout"] = LONGVAL["gtimeout"] = " --signal --kill-after "
      SHORTVAL["xargs"] = "IJRSnPLsdEa"
      LONGVAL["xargs"] = " --max-args --max-procs --max-chars --delimiter --arg-file "
      SHORTVAL["exec"] = "a"; SHORTVAL["time"] = "of"
      SHORTVAL["commit"] = "mFCct"; STUCK["commit"] = "S"
      LONGVAL["commit"] = " --message --file --reuse-message --reedit-message --fixup --squash --author --date --template --cleanup --trailer --pathspec-from-file "
      QN = 0; HLN = 0; found = 0
      reset_state("T")
    }
    { if (!found) feed($0) }
    END {
      if (found) exit
      eot()
      for (qi = 1; qi <= QN; qi++) {
        if (QH[qi]) {   # lines QH to QT of HL
          reset_state("H")
          for (k = QH[qi]; k <= QT[qi]; k++) feed(HL[k])
        } else {
          reset_state("T")
          n = split(QT[qi], parts, "\n")
          for (k = 1; k <= n; k++) feed(parts[k])
        }
        eot()
      }
    }
  '
}

sid=$(field session_id)
tool=$(field tool_name)
[ -n "$tool" ] || exit 0
cwd=$(field cwd)
[ -n "$cwd" ] || cwd=${CLAUDE_PROJECT_DIR:-$PWD}
cwd=$(real_path "$cwd")

case "$tool" in
  EnterWorktree)
    [ -n "$(wave_roots "$cwd" "$sid")" ] || exit 0
    deny "EnterWorktree is not for subagents: it moves the session's isolation pin for every sibling. Work at the absolute WORKTREE path in your prompt. NEEDS FROM ORCHESTRATOR"
    ;;

  Bash)
    cmd=$(field command tool_input)
    [ -n "$cmd" ] || exit 0
    [ -n "$(wave_roots "$cwd" "$sid")" ] || exit 0
    sub=$(printf '%s\n' "$cmd" | git_writes)
    [ -n "$sub" ] || exit 0
    deny "git $sub writes to the repository every agent shares, so only the orchestrator runs it. Stop and list it under NEEDS FROM ORCHESTRATOR."
    ;;

  Edit|Write|NotebookEdit)
    target=$(field file_path tool_input)
    [ -n "$target" ] || target=$(field notebook_path tool_input)
    [ -n "$target" ] || exit 0
    target=$(real_path "$target" "$cwd")
    if wr=$(wave_root "$target" "$sid"); then
      :
    else
      wr=$(wave_roots "$cwd" "$sid")
      wr=${wr%%$'\n'*}
      [ -n "$wr" ] || exit 0
    fi

    case "$target" in
      "$wr"/*)
        rel=${target#"$wr"/}
        if wave_surfaces "$wr" | path_matches_surfaces "$rel"; then exit 0; fi
        deny "$rel is outside the OUTPUT surface of the wave in $wr. Stop and list it under NEEDS FROM ORCHESTRATOR instead of writing it."
        ;;
    esac

    proj=$(project_root "$wr")
    kind=""
    case "$target" in
      "$proj"/.claude/worktrees/*) kind="another worktree" ;;
    esac
    if [ -z "$kind" ]; then
      while IFS= read -r w; do
        [ -n "$w" ] || continue
        case "$target" in "$w"/*) kind="another worktree" ;; esac
      done < <(project_worktrees "$proj")
    fi
    if [ -z "$kind" ]; then
      case "$target" in "$proj"/*) kind="main checkout" ;; esac
    fi
    [ -n "$kind" ] || exit 0
    deny "$target is in the $kind, not in the worktree of the wave, $wr. Write it there, or stop and list it under NEEDS FROM ORCHESTRATOR."
    ;;

  *) exit 0 ;;
esac
exit 0
