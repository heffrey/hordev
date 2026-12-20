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
# the payload does not say which agent it is (HV-004); aliases; git started
# by a script, make or find -exec; git held in a variable; a heredoc piped to a
# shell; files written through Bash. The guard does not follow cd, so git that
# writes is refused in a scratch repository too.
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
# bodies, and the strings given to bash -c, sh -c, zsh -c and eval.
#
# Each frame is one level of nesting (the top level, a $(...), a backtick, an
# arithmetic $((...))). MODE is the quote state of a frame. A command is judged
# when it ends, and strings to re-read are queued and read after the text.
git_writes() {
  LC_ALL=C awk '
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
    function queue(t) { QN++; QT[QN] = t }
    function in_list(x, L) { return x != "" && index(L, " " x " ") > 0 }
    function pre(x, p) { return substr(x, 1, length(p)) == p }
    function any_arg(f, j, n, L,   k) {
      for (k = j + 1; k <= n; k++) if (in_list(CW[f, k], L)) return 1
      return 0
    }
    function any_short_n(f, j, n,   k, w) {
      for (k = j + 1; k <= n; k++) {
        w = CW[f, k]
        if (w ~ /^-[^-]/ && index(w, "n")) return 1
      }
      return 0
    }
    function is_value_opt(b, w) {
      if (b == "sudo") return in_list(w, " -u -g -h -p -C -D -R -T -U -r -t --user --group --host --prompt --close-from --chdir --chroot --command-timeout --other-user --role --type ")
      if (b == "env") return in_list(w, " -u -C --unset --chdir ")
      if (b == "nice") return in_list(w, " -n --adjustment ")
      if (b == "timeout" || b == "gtimeout") return in_list(w, " -s -k --signal --kill-after ")
      if (b == "xargs") return in_list(w, " -I -J -R -S -n -P -L -s -d -E -a --max-args --max-procs --max-chars --delimiter --arg-file ")
      return 0
    }
    function skip_wrapper(f, i, b, n,   w) {
      i++
      while (i <= n) {
        w = CW[f, i]
        if (w ~ /^[A-Za-z_][A-Za-z0-9_]*=/) { i++; continue }
        if (w ~ /^-/) { i += (is_value_opt(b, w) ? 2 : 1); continue }
        if ((b == "timeout" || b == "gtimeout") && w ~ /^[0-9.]+[smhd]?$/) { i++; continue }
        break
      }
      return i
    }
    # config_reads: one key, or a form that only reads.
    function config_reads(f, j, n,   k, w, pos, first) {
      for (k = j + 1; k <= n; k++) {
        w = CW[f, k]
        if (pre(w, "--get") || w == "--list" || w == "-l") return 1
        if (in_list(w, " --add --replace-all --unset --unset-all --rename-section --remove-section --edit -e ")) return 0
        if (in_list(w, " -f --file --blob --type --default --comment ")) { k++; continue }
        if (w ~ /^-/) continue
        if (++pos == 1) first = w
      }
      if (first == "get" || first == "list") return 1
      return pos == 1 && first != "edit"
    }
    # fetch_writes: a refspec after the remote that names a local branch.
    function fetch_writes(f, j, n,   k, w, pos, i) {
      for (k = j + 1; k <= n; k++) {
        w = CW[f, k]
        if (in_list(w, " --depth --deepen --shallow-since --shallow-exclude --refmap --negotiation-tip --filter --upload-pack --server-option -o -j --jobs ")) { k++; continue }
        if (w ~ /^-/ || ++pos == 1) continue
        i = index(w, ":")
        if (i && i < length(w) && !pre(substr(w, i + 1), "refs/remotes/")) return 1
      }
      return 0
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
      if (in_list(s, DENY)) return 1
      if (!in_list(s, COND)) return 0
      if (s == "stash") return !(a1 == "list" || a1 == "show")
      if (s == "worktree") return a1 != "list"
      if (s == "branch") {
        if (a1 ~ /^-v+$/ || a1 == "--verbose") return a2 != "" && a2 !~ /^-/   # git branch -v name creates one
        return cnt > 0 && !(a1 ~ /^-[alrv]+$/ || in_list(a1, BRANCH) || pre(a1, "--sort") || pre(a1, "--format"))
      }
      if (s == "tag") return cnt > 0 && !(in_list(a1, TAG) || pre(a1, "-n") || pre(a1, "--sort") || pre(a1, "--format"))
      if (s == "remote") {
        if (a1 == "-v" || a1 == "--verbose") { a1 = a2; cnt-- }
        return cnt > 0 && !in_list(a1, " show get-url ")
      }
      if (s == "config") return !config_reads(f, j, n)
      if (s == "fetch") return fetch_writes(f, j, n)
      if (s == "sparse-checkout") return a1 != "list"
      if (s == "symbolic-ref") return any_arg(f, j, n, " -d --delete -m ") || names(f, j, n) > 1
      if (s == "replace") return cnt > 0 && !(a1 == "-l" || a1 == "--list")
      if (s == "submodule") return cnt > 0 && !(a1 == "status" || a1 == "summary")
      if (s == "apply") return !any_arg(f, j, n, " --check --stat --numstat --summary ")
      if (s == "clean") return !(any_arg(f, j, n, " --dry-run ") || any_short_n(f, j, n))
      if (s == "reflog") return a1 == "expire" || a1 == "delete"
      if (s == "notes") return cnt > 0 && !(a1 == "list" || a1 == "show")
      if (s == "bisect") return a1 != "log"
      return 0
    }
    function end_command(f,   n, i, b, j, s, k) {
      n = NW[f]; NW[f] = 0; SK[f] = 0
      i = 1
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
      }
    }
    function line_end(   f) {
      f = sp
      if (JOINED) { JOINED = 0; return }
      if (MODE[f] != "") { WB[f] = WB[f] "\n"; IW[f] = 1; return }
      if (FT[f] == "A") return
      flush_word(f); end_command(f)
    }
    function eot(   ) {
      while (sp >= 1) {
        flush_word(sp); end_command(sp)
        if (sp == 1) break
        pop()
      }
    }
    function read_word(   out, c, q) {
      out = ""
      while (POS <= LN) {
        c = substr(LINE, POS, 1)
        if (c == " " || c == "\t" || c == ";" || c == "&" || c == "|" || c == "<" || c == ">" || c == "(" || c == ")") break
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
      if (c == "$" && d == "(") {
        if (substr(LINE, POS + 2, 1) == "(") { POS += 3; push("A") }
        else { POS += 2; push("C") }
        return
      }
      if (c == "`") { POS++; push("B"); return }
      add_char(f, c); POS++
    }
    function in_arith(   f, c, d) {
      f = sp; c = substr(LINE, POS, 1); d = substr(LINE, POS + 1, 1)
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
      if (c == "$" && d == "(") {
        IW[f] = 1
        if (substr(LINE, POS + 2, 1) == "(") { POS += 3; push("A") }
        else { POS += 2; push("C") }
        return
      }
      if (c == "`") { IW[f] = 1; POS++; push("B"); return }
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
          HD_N++; HD_DELIM[HD_N] = read_word(); HD_STRIP[HD_N] = HDSTRIP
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
      else in_cmd()
    }
    function feed(s,   t, k) {
      if (HD_N > 0) {
        t = s
        if (HD_STRIP[1]) sub(/^\t+/, "", t)
        if (t == HD_DELIM[1]) {
          for (k = 1; k < HD_N; k++) { HD_DELIM[k] = HD_DELIM[k + 1]; HD_STRIP[k] = HD_STRIP[k + 1] }
          HD_N--
        }
        return
      }
      LINE = s; LN = length(s); POS = 1
      while (POS <= LN) step()
      line_end()
    }
    function reset_state() { sp = 0; push("T"); HD_N = 0; JOINED = 0 }
    BEGIN {
      KW = " { ! then do else elif if while until coproc "
      DENY = " add am checkout checkout-index cherry-pick commit fast-import filter-branch filter-repo gc maintenance merge mv pack-refs prune prune-packed pull push read-tree rebase repack reset restore revert rm stage subtree switch update-index update-ref "
      COND = " stash worktree branch tag remote config submodule apply clean reflog notes bisect fetch sparse-checkout symbolic-ref replace "
      WRAP = " sudo env command time nohup nice exec timeout gtimeout xargs "
      BRANCH = " --all --list --remotes --show-current --contains --no-contains --merged --no-merged --points-at "
      TAG = " -l --list --contains --no-contains --merged --no-merged --points-at "
      QN = 0; found = 0
      reset_state()
    }
    { if (!found) feed($0) }
    END {
      if (found) exit
      eot()
      for (qi = 1; qi <= QN; qi++) {
        reset_state()
        n = split(QT[qi], parts, "\n")
        for (k = 1; k <= n; k++) feed(parts[k])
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
