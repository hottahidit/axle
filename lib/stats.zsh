# `axle stats`: what you run, what's slow, what fails, where your time goes. Read from the
# history log (core/events.zsh); loaded when first used.
#
#   axle stats [--here] [--days N]     the whole log (or the last N days)
#   axle stats --week [--here]         the last 7 days, compared with the 7 before
#   axle stats --project [name|dir]    one project (default: the one you're in)
#
# Time in a project is the time you were working in it: each command's own run time, plus
# the pause until your next command in the same project when it's under 10 minutes (a
# longer pause is a break). Overlapping commands (two shells) aren't counted twice.
#
# A project is the folder's project root (git, pyproject.toml, package.json, ...: the same
# rule as `axle run`). A folder that's gone is counted under its top folder that's gone too.
#
# The weekly line (AXLE_WEEKLY=1, off by default): once every 7 days, one line before the
# prompt with last week in short, in whichever shell gets there first.

typeset -gi _axle_stats_gap=600          # seconds of pause that still count as working

# --- projects ---------------------------------------------------------------------

# The project root <dir> belongs to (REPLY; empty outside any project).
_axle_stats_root() {
  local dir=$1 up
  REPLY=''
  if [[ -d $dir ]]; then
    _axle_project_root $dir && REPLY=$reply[1]
    return 0
  fi
  [[ $dir == /* ]] || return 0
  # Gone: its top folder that's gone too, unless what's left is itself in a project.
  up=$dir
  while [[ ${up:h} != $up && ! -d ${up:h} ]]; do up=${up:h}; done
  if _axle_project_root ${up:h}; then
    REPLY=$reply[1]
  elif [[ ${up:h} != (/|/tmp|/private/tmp|/var/tmp|${${TMPDIR:-/tmp}%/}) ]]; then
    REPLY=$up
  fi
  return 0
}

# For awk: each folder in the log since <epoch> with its project root (dir TAB root).
_axle_stats_map() {
  local d
  for d in ${(f)"$(command awk -F'\t' -v since=$1 \
      'NF == 6 && $1 >= since && !seen[$4]++ { print $4 }' $_axle_hist_file 2>/dev/null)"}; do
    _axle_stats_root $d
    print -r -- "$d"$'\t'"$REPLY"
  done
}

# --- the summaries ----------------------------------------------------------------

# _axle_stats_awk <mode: all|week|line|project> <since> <here> <project root>
# Reads the folder map (stdin) and the log. Prints plain text (outside text in it: commands,
# folder names; callers escape it before anything expands prompt sequences).
_axle_stats_awk() {
  command awk -F'\t' -v mode=$1 -v since=$2 -v here="$3" -v want="$4" -v home="$HOME" \
      -v now=$EPOCHSECONDS -v gap=$_axle_stats_gap '
    # Outside text (commands, folder names) is shown with control characters as "?".
    function clean(s) { gsub(/[[:cntrl:]]/, "?", s); return s }
    function short(d) { return clean(index(d, home) == 1 ? "~" substr(d, length(home) + 1) : d) }
    function trim(s, w) { s = clean(s); return length(s) > w ? substr(s, 1, w - 1) "…" : s }
    function pad(s, w) { while (length(s) < w) s = s " "; return s }
    function num(n,   s, r) {
      s = sprintf("%d", n); r = ""
      while (length(s) > 3) { r = "," substr(s, length(s) - 2) r; s = substr(s, 1, length(s) - 3) }
      return s r
    }
    function hrs(s) {
      if (s < 3600) return sprintf("%d min", int(s / 60 + 0.5))
      return s < 36000 ? sprintf("%.1f h", s / 3600) : sprintf("%d h", int(s / 3600 + 0.5))
    }
    function pct(a, b) { return b ? sprintf("%.0f%%", 100 * a / b) : "0%" }
    # The k biggest of arr (by value) into order[1..]; how many there are.
    function top(arr, k,   i, j, best, bk, out) {
      for (i = 1; i <= k; i++) {
        best = -1e300; bk = ""
        for (j in arr) if (!(j in out) && arr[j] > best) { best = arr[j]; bk = j }
        if (bk == "") break
        out[bk] = 1; order[i] = bk
      }
      return i - 1
    }
    # Working time: [s, e] continues from the last command of the same key when the pause
    # was short; the part already counted is not counted twice.
    function work(k, s, e,   add) {
      if ((k in last) && s - last[k] <= gap) s = last[k]
      add = e - s
      if (!(k in last) || e > last[k]) last[k] = e
      return add > 0 ? add : 0
    }
    BEGIN { for (i = 0; i < 2; i++) n[i] = fails[i] = total[i] = 0 }
    FILENAME == ARGV[1] { root[$1] = $2; next }
    NF != 6 || $1 !~ /^[0-9]+$/ || $1 < since { next }
    here != "" && $4 != here && index($4, here "/") != 1 { next }
    {
      p = ($4 in root) ? root[$4] : ""
      if (mode == "project" && p != want) next
      # Which window: week mode: 0 = the last 7 days, 1 = the 7 before; project mode: weeks
      # back from now; otherwise everything is 0.
      w = 0
      if (mode == "week" || mode == "line") {
        w = int((now - $1) / 604800); if (w > 1) next
      } else if (mode == "project") wk = int((now - $1) / 604800)
      # (The entries of both windows exist as numbers from the start: gawk 5.2 mishandles an
      # element that does not exist yet when it is read or passed to a function.)
      for (i = 0; i < 2; i++) { runs[i, $6] += 0; tm[i, $6] += 0; failed[i, $6] += 0 }
      bad = ($2 != 0 && $2 != 130)
      n[w]++; if (bad) fails[w]++
      split($6, words, " "); prog[w, words[1]]++
      runs[w, $6]++; tm[w, $6] += $3; if (bad) failed[w, $6]++
      cmds[$6] = 1; dirs[w, $4]++
      t = work(w SUBSEP p, $1 - $3, $1)
      busy[0, p] += 0; busy[1, p] += 0; busy[w, p] += t; projs[p] = 1
      total[w] += work(w SUBSEP "\001all", $1 - $3, $1)
      if (mode == "project") { weekly[wk] += t; if (wk > oldest) oldest = wk }
      if (first == "" || $1 < first) first = $1
      lastat = $1
    }
    # A project as shown: its folder name, or its path when two share a name.
    function label(p,   b, q) {
      if (p == "") return "outside a project"
      b = clean(p); sub(/.*\//, "", b)
      for (q in projs) if (q != p && q != "" && substr(q, length(q) - length(b)) == "/" b) return short(p)
      return b
    }
    function was(cur, prev, f) {
      if (prev == "" || prev == 0) return "new"
      return "was " (f == "h" ? hrs(prev) : f == "%" ? prev : num(prev))
    }
    # One line: <left>, and <right> lined up after it when there is one.
    function row(left, w, right) { print (right == "" ? left : pad(left, w) "  " right) }
    function section(w,   k, c, i, avg, rate, prev) {
      for (c in cmds) if (runs[w, c] >= 3) avg[c] = tm[w, c] / runs[w, c]
      k = top(avg, 5); printf "\n  slowest (average, run 3+ times)\n"
      if (!k) print "    nothing yet"
      for (i = 1; i <= k; i++) {
        c = order[i]; prev = ""
        if (mode == "week" && runs[1, c])
          prev = sprintf("%s from %.1fs", avg[c] >= tm[1, c] / runs[1, c] ? "up" : "down", tm[1, c] / runs[1, c])
        row(sprintf("    %6.1fs  %s", avg[c], trim(c, 44)), 56, prev)
      }
      for (c in cmds) if (runs[w, c] >= 3 && failed[w, c]) rate[c] = failed[w, c] / runs[w, c]
      k = top(rate, 5); printf "\n  fails most often (run 3+ times)\n"
      if (!k) print "    nothing fails repeatedly"
      for (i = 1; i <= k; i++) {
        c = order[i]; prev = ""
        if (mode == "week" && runs[1, c]) prev = sprintf("was %.0f%%", 100 * failed[1, c] / runs[1, c])
        row(sprintf("    %5.0f%%  %s  (%d of %d)", 100 * rate[c], trim(c, 44), failed[w, c], runs[w, c]), 56, prev)
      }
    }
    function mostrun(w,   c, k, i, r) {
      for (c in cmds) if (runs[w, c]) r[c] = runs[w, c]
      k = top(r, 8); printf "\n  most run\n"
      for (i = 1; i <= k; i++) {
        c = order[i]
        row(sprintf("    %6d  %s", runs[w, c], trim(c, 44)), 56, mode == "week" ? was(runs[w, c], runs[1, c]) : "")
      }
    }
    function projects(w, k,   p, i, b) {
      for (p in projs) if (busy[w, p] > 0) b[p] = busy[w, p]
      k = top(b, k); printf "\n  time per project\n"
      if (!k) print "    nothing yet"
      for (i = 1; i <= k; i++) {
        p = order[i]
        row(sprintf("    %s  %8s", pad(trim(label(p), 22), 22), hrs(busy[w, p])), 36,
            mode == "week" ? (busy[1, p] ? "was " hrs(busy[1, p]) : "new") : "")
      }
    }
    END {
      if (mode == "line") {
        if (!n[0]) exit
        out = "Last week: " num(n[0]) " commands"
        for (p in projs) if (p != "" && busy[0, p] > 0) b[p] = busy[0, p]
        if (top(b, 1)) out = out ", most time in " label(order[1]) " (" hrs(busy[0, order[1]]) ")"
        # The command that got slower the most (run 3+ times in both weeks, 1 s or more now).
        worst = 0
        for (c in cmds) if (runs[0, c] >= 3 && runs[1, c] >= 3 && tm[0, c] / runs[0, c] >= 1) {
          r = (tm[0, c] / runs[0, c]) / (tm[1, c] / runs[1, c] + 0.001)
          if (r >= 1.5 && r > worst) { worst = r; wc = c }
        }
        if (worst) out = out "; " trim(wc, 30) " got " (worst < 2 ? sprintf("%.1f", worst) : sprintf("%d", worst)) "× slower"
        print out "."
        exit
      }
      if (!n[0]) { print "  nothing recorded in this range"; exit }
      if (mode == "week") {
        printf "  %s commands (%s), %s active (%s), %s failed (%s)\n", num(n[0]), was(n[0], n[1]),
          hrs(total[0]), total[1] ? "was " hrs(total[1]) : "new", pct(fails[0], n[0]), n[1] ? "was " pct(fails[1], n[1]) : "new"
        projects(0, 8); mostrun(0); section(0)
        exit
      }
      if (mode == "project") {
        printf "  %s commands, %s active, %s failed\n", num(n[0]), hrs(total[0]), pct(fails[0], n[0])
        printf "\n  by week\n"
        for (i = 0; i <= oldest && i < 8; i++) {
          if (weekly[i] > max) max = weekly[i]
        }
        for (i = 0; i <= oldest && i < 8; i++) {
          bar = ""; for (j = 0; j < (max ? int(20 * weekly[i] / max + 0.5) : 0); j++) bar = bar "█"
          printf "    %s  %8s  %s\n", pad(i == 0 ? "this week" : i == 1 ? "a week ago" : i " weeks ago", 11), hrs(weekly[i]), bar
        }
        mostrun(0); section(0)
        exit
      }
      for (key in tm) secs += tm[key]
      printf "  %d commands, %.0f%% failed, %.1f h spent running them\n", n[0], 100 * fails[0] / n[0], secs / 3600
      for (key in prog) { split(key, kp, SUBSEP); pr[kp[2]] = prog[key] }
      k = top(pr, 8); printf "\n  most used programs\n"
      for (i = 1; i <= k; i++) printf "    %6d  %s\n", pr[order[i]], trim(order[i], 60)
      section(0)
      if (here == "") {
        projects(0, 5)
        for (key in dirs) { split(key, kp, SUBSEP); dd[kp[2]] = dirs[key] }
        k = top(dd, 5); printf "\n  busiest folders\n"
        for (i = 1; i <= k; i++) printf "    %6d  %s\n", dd[order[i]], short(order[i])
      }
    }' /dev/stdin $_axle_hist_file
}

# --- the command ------------------------------------------------------------------

_axle_cmd_stats() {
  local here='' days=0 mode=all name='' usage='usage: axle stats [--here] [--days N] | --week [--here] | --project [name]'
  while (( $# )); do
    case $1 in
      --here) here=$PWD ;;
      --days) days=$2; [[ $days == <-> ]] || { print -u2 -r -- "axle stats: --days needs a number"; return 1 }; shift ;;
      --week) mode=week ;;
      --project) mode=project; [[ -n $2 && $2 != -* ]] && { name=$2; shift } ;;
      *) print -u2 -r -- $usage; return 1 ;;
    esac
    shift
  done
  [[ -r $_axle_hist_file ]] || { print -r -- "axle: no commands recorded yet"; return }
  local -i since=0
  (( days > 0 )) && since=$(( EPOCHSECONDS - days * 86400 ))
  [[ $mode == week ]] && since=$(( EPOCHSECONDS - 2 * 604800 ))
  local h=${_axle_c[accent]:-magenta} m=${_axle_c[muted]:-244}
  local map=$(_axle_stats_map $since) want=''
  if [[ $mode == project ]]; then
    _axle_stats_find "$name" "$map" || return 1
    want=$REPLY
    here=''
  fi
  local scope='all folders'; [[ -n $here ]] && scope=${here/#$HOME/~}
  case $mode in
    week)    scope+=' · the last 7 days, compared with the 7 before' ;;
    project) scope=${${want:t}}' · '${want/#$HOME/~} ;;
  esac
  (( days > 0 )) && [[ $mode != week ]] && scope+=" · last $days days"
  scope=${scope//[[:cntrl:]]/?}
  _axle_printp "%B%F{$h}axle stats%f%b %F{$m}· ${scope//\%/%%}%f"
  print -r -- $map | _axle_stats_awk $mode $since "$here" "$want"
}

# The log's own spelling of the root in REPLY, when they're the same folder reached another
# way (a symlink; macOS's /var is /private/var): the log has the path as it was typed.
_axle_stats_same() {
  local r
  (( ${roots[(Ie)$REPLY]} )) && return
  for r in $roots; do
    [[ -d $r && ${r:A} == ${REPLY:A} ]] && { REPLY=$r; return }
  done
}

# Which project `--project [name]` means (REPLY = its root): a folder, a project's name (or
# part of it) from the log, or the project you're in.
_axle_stats_find() {
  setopt localoptions extendedglob
  local name=$1
  local -a roots=(${(u)${${(f)2}#*$'\t'}:#}) hits
  if [[ -z $name ]]; then
    _axle_project_root && { REPLY=$reply[1]; _axle_stats_same; return 0 }
    print -u2 -r -- "axle stats: not in a project here; axle stats --project <name>"
    return 1
  fi
  if [[ -d $name ]]; then
    _axle_stats_root ${name:a}
    [[ -n $REPLY ]] && { _axle_stats_same; return 0 }
  fi
  hits=(${(M)roots:#*/(#i)${(b)name}})
  (( ${#hits} )) || hits=(${(M)roots:#*/[^/]#(#i)${(b)name}[^/]#})
  if (( ${#hits} == 1 )); then
    REPLY=$hits[1]
    return 0
  elif (( ${#hits} > 1 )); then
    print -u2 -r -- "axle stats: '$name' could be: ${(j:, :)${hits/#$HOME/~}} (give its folder)"
  else
    print -u2 -r -- "axle stats: no project called '$name' in the history"
  fi
  return 1
}

# --- the weekly line --------------------------------------------------------------

typeset -g _axle_weekly_file=${XDG_CACHE_HOME:-$HOME/.cache}/axle/weekly

# Called before a prompt when it's due (see axle.plugin.zsh): once every 7 days, across
# all shells, and only once the log goes back a week.
_axle_weekly_check() {
  local -i stamp=0 oldest=0
  local line=''
  [[ -r $_axle_weekly_file ]] && read -r line < $_axle_weekly_file
  [[ $line == <-> ]] && stamp=$line
  if (( EPOCHSECONDS - stamp < 604800 )); then
    _axle_weekly_next=$(( stamp + 604800 ))           # (another shell showed it)
    return 0
  fi
  line=''
  [[ -r $_axle_hist_file ]] && read -r line < $_axle_hist_file
  # (Checked before it counts: text from a file must never reach arithmetic.)
  if [[ ${line%%$'\t'*} == <-> ]]; then oldest=${line%%$'\t'*}; else oldest=$EPOCHSECONDS; fi
  if (( EPOCHSECONDS - oldest < 604800 )); then
    _axle_weekly_next=$(( oldest + 604800 ))          # (not a week of history yet)
    return 0
  fi
  mkdir -p ${_axle_weekly_file:h} 2>/dev/null
  print -r -- $EPOCHSECONDS >| $_axle_weekly_file 2>/dev/null
  _axle_weekly_next=$(( EPOCHSECONDS + 604800 ))
  local -i since=$(( EPOCHSECONDS - 2 * 604800 ))
  local text=$(_axle_stats_map $since | _axle_stats_awk line $since '' '')
  [[ -n $text ]] || return 0
  _axle_printp "%F{${_axle_c[muted]:-244}}${text//\%/%%} axle stats --week%f"
}
