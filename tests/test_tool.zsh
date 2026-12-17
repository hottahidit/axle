# The axle tool: history, suggestions, jump, stats, drops, env.

# Run a command through the tool's events: _run <exit> <dir> <command>
_run() {
  cd $2
  _axt_preexec "$3"
  ( exit $1 )
  _axt_precmd
}

test_history_is_recorded() {
  load_tool
  mkdir -p $T/a
  _run 0 $T/a 'make build'
  _run 2 $T/a 'make test'
  _run 0 $T/a ' secret --token x'                 # a leading space: not recorded
  local -a lines=("${(@f)$(<$_axle_hist_file)}")
  assert_eq ${#lines} 2 "two commands recorded"
  local -a f=("${(@ps:\t:)lines[2]}")
  assert_eq "$f[2]|$f[4]|$f[5]|$f[6]" "2|$T/a|make build|make test" "exit, folder, previous, command"
}

test_suggestions_rank_by_folder_and_sequence() {
  AXLE_SUGGEST=1 load_tool
  local now=$EPOCHSECONDS
  _axle_sg_ready=1
  _axle_sg_learn $now 0 /w/api '' 'git commit -m "fix"'
  _axle_sg_learn $now 0 /w/web '' 'git checkout -b nav'
  _axle_sg_learn $now 0 /w/api '' 'git add .'
  _axle_sg_learn $now 0 /w/api 'git add .' 'git commit -m "fix"'
  _axle_sg_learn $now 1 /w/api '' 'npm run deploy'
  _axle_sg_learn $now 0 /w/api '' 'npm run dev'
  PWD=/w/api _axle_ev_prev=''; _axle_sg_find 'git c'; assert_eq "$REPLY" 'git commit -m "fix"' "in api"
  PWD=/w/web; _axle_sg_find 'git c'; assert_eq "$REPLY" 'git checkout -b nav' "in web"
  PWD=/w/api _axle_ev_prev='git add .'; _axle_sg_find 'git'; assert_eq "$REPLY" 'git commit -m "fix"' "after git add ."
  _axle_sg_find 'npm run d'; assert_eq "$REPLY" 'npm run dev' "never offers what only failed"
}

test_suggestion_history_fallback_is_one_line() {
  # Regression: (R) on $history returned every match, glued together.
  local out=$(zsh -fic "HISTSIZE=100
    print -s 'claude --continue'; print -s claude; print -s 'claude --continue'; print -s 'claude --resume x'
    print -s 'ls'      # (a one-shot shell hides the newest entry from \$history until another follows)
    source $ROOT/axle.plugin.zsh >/dev/null 2>&1
    _axle_sg_ready=1; _axle_sg_find cl; print -r -- \$REPLY" 2>/dev/null)
  assert_eq "${out##*$'\n'}" "claude --resume x" "the newest single match"
}

test_jump_ranks_where_you_work() {
  load_tool
  mkdir -p $T/repos/api $T/repos/web $T/notes/api-docs
  repeat 5 _run 0 $T/repos/api 'make'
  repeat 2 _run 0 $T/notes/api-docs 'ls'
  _run 0 $T/repos/web 'ls'
  cd $T
  local -a reply
  _axle_jump_rank api; assert_eq "$reply[1]" "$T/repos/api" "most used match first"
  _axle_jump_rank re we; assert_eq "$reply[1]" "$T/repos/web" "words in order"
  _axle_jump api >/dev/null; assert_eq $PWD "$T/repos/api" "j goes there"
}

test_stats_summarise() {
  load_tool
  mkdir -p $T/p
  repeat 3 _run 0 $T/p 'make build'
  repeat 3 _run 1 $T/p 'make test'
  local out=$(_axle_cmd_stats 2>&1)
  assert_match "$out" '*6 commands, 50% failed*' "totals"
  assert_match "$out" '*100%  make test*' "fails most often"
}

# A history with known numbers, counted by hand (see the comments). Folders: shop (git),
# shop/src, axle (pyproject.toml), gone/x (deleted: counted as the project "gone").
_week_fixture() {
  mkrepo $T/shop; mkdir -p $T/shop/src $T/axle; touch $T/axle/pyproject.toml
  local -i N=$EPOCHSECONDS
  mkdir -p ${_axle_hist_file:h}
  # _rec <seconds ago> <exit> <run time> <folder> <command>   (in the order they finished)
  _rec() { print -r -- "$(( N - $1 ))"$'\t'$2$'\t'$3$'\t'$T/$4$'\t'$'\t'$5 >> $_axle_hist_file }
  # The week before: shop 3600 + 18 (a 20-minute pause, then three runs at once) = 1.0 h.
  _rec 691200 0 3600.00 shop 'vim app.py'
  repeat 3 _rec 690000 0 18.00 shop 'npm test'
  # This week. shop: 5400 + 200 (pause 180 s, counted) + 20 (pause 2380 s, not) + 120 + 30
  # = 5770 s = 1.6 h. axle: 60 s. gone: 42 s. All together: 6120 s = 1.7 h.
  _rec 3600 0 5400.00 shop 'vim app.py'
  _rec 3550 0 60.00 axle 'pytest'
  _rec 3400 0 20.00 shop 'make'
  _rec 1000 1 20.00 shop/src 'make'
  _rec 880 0 30.00 shop 'make'
  _rec 850 0 0.10 shop 'ls'
  _rec 500 2 42.00 gone/x 'npm test'
  _rec 500 2 42.00 gone/x 'npm test'
  _rec 500 0 42.00 gone/x 'npm test'
}

test_stats_week_matches_a_hand_count() {
  load_tool; _week_fixture
  local out=$(_axle_cmd_stats --week 2>&1)
  assert_contains "$out" "9 commands (was 4), 1.7 h active (was 1.0 h), 33% failed (was 0%)" "totals"
  assert_match "$out" '*time per project
    shop  *1.6 h  was 1.0 h
    axle  *1 min  new
    gone  *1 min  new*' "time per project"
  assert_match "$out" '*make  *new*' "most run: new this week"
  assert_match "$out" '*npm test  *was 3*' "most run: compared"
  assert_match "$out" '*42.0s  npm test  *up from 18.0s*' "slower than the week before"
  assert_match "$out" '*23.3s  make
*' "nothing to compare: nothing after it"
  assert_match "$out" '*67%  npm test  \(2 of 3\)  *was 0%*' "fails most often"
  assert_not_match "$out" '*[0-9]s  vim app.py*' "run fewer than 3 times: not among the slowest"
}

test_stats_project() {
  load_tool; _week_fixture
  # shop over both weeks: 5 + 4 commands, 5770 + 3618 s, 1 failed.
  local out=$(_axle_cmd_stats --project shop 2>&1)
  assert_contains "$out" "axle stats · shop" "named"
  assert_contains "$out" "9 commands, 2.6 h active, 11% failed" "totals"
  assert_match "$out" '*this week  *1.6 h  █*' "this week"
  assert_match "$out" '*a week ago  *1.0 h  █*' "the week before"
  assert_eq "$(cd $T/shop/src && _axle_cmd_stats --project 2>&1 | head -1)" "$(_axle_cmd_stats --project sho 2>&1 | head -1)" \
    "no name: the project you're in; part of a name works"
  assert_contains "$(_axle_cmd_stats --project gone 2>&1)" "3 commands" "a deleted folder's project"
  assert_contains "$(_axle_cmd_stats --project nope 2>&1)" "no project called 'nope'" "unknown"
  assert_contains "$(cd $T && _axle_cmd_stats --project 2>&1)" "not in a project here" "outside any project"
  _axle_cmd_stats --days x >/dev/null 2>&1 && fail "--days takes a number"
  return 0
}

test_weekly_line_shows_once() {
  load_tool
  mkdir -p ${_axle_hist_file:h}
  print -r -- "$(( EPOCHSECONDS - 3 * 86400 ))"$'\t0\t1.00\t'$T$'\t\tls' > $_axle_hist_file
  _axle_weekly_prompt
  [[ $functions[_axle_weekly_check] == *_axle_lazy_load* ]] || fail "off by default: nothing loaded"
  AXLE_WEEKLY=1
  assert_eq "$(_axle_weekly_prompt 2>&1)" "" "not a week of history yet"
  rm -f $_axle_hist_file; _week_fixture
  _axle_weekly_next=0
  _axle_weekly_prompt > $T/out 2>&1
  nocolor "$(<$T/out)"
  assert_eq "$REPLY" "Last week: 9 commands, most time in shop (1.6 h); npm test got 2× slower. axle stats --week" "the line"
  assert_eq "$(_axle_weekly_prompt 2>&1)" "" "once"
  _axle_weekly_next=0                                     # (another shell)
  assert_eq "$(_axle_weekly_prompt 2>&1)" "" "once across shells"
}

test_drops() {
  load_theme
  local D=$ROOT/tools/axle-drop
  $D build "build ok" --level ok
  $D ci "tests failed" --level alarm
  $D gone "x" --while-pid 999999
  $D old "x" --ttl 1s
  $D here "only in p" --dir $T/p 2>/dev/null || { mkdir -p $T/p; $D here "only in p" --dir $T/p }
  sleep 1.2
  cd $T
  REPLY='' _axle_pinned=0; _axle_seg_drops; plain "$REPLY"
  assert_match "$REPLY" '*tests failed*build ok*' "alarm first, then ok"
  assert_not_match "$REPLY" '*only in p*' "folder-scoped drop hidden elsewhere"
  assert_eq $_axle_pinned 1 "an alarm pins the segment"
  [[ ! -e $XDG_CACHE_HOME/axle/drops/gone && ! -e $XDG_CACHE_HOME/axle/drops/old ]] ||
    fail "dead-process and expired drops are cleaned up"
}

test_env_switches_venvs_without_running_activate() {
  load_tool
  mkdir -p $T/proj/.venv/bin $T/proj/src $T/out
  print -l 'home = /usr/bin' "prompt = 'shop'" > $T/proj/.venv/pyvenv.cfg
  print "touch $T/activate-ran" > $T/proj/.venv/bin/activate
  cd $T/proj/src; _axle_env_sync >/dev/null
  assert_eq "$VIRTUAL_ENV" "$T/proj/.venv" "activated"
  assert_eq "$path[1]" "$T/proj/.venv/bin" "its bin first on PATH"
  [[ ! -e $T/activate-ran ]] || fail "the activate script was run"
  cd $T/out; _axle_env_sync >/dev/null
  assert_eq "${VIRTUAL_ENV:-}" "" "deactivated"
  (( ! ${path[(Ie)$T/proj/.venv/bin]} )) || fail "removed from PATH"
}

test_suggest_strategies_and_settings() {
  AXLE_SUGGEST=1 load_tool
  _axle_sg_ready=1
  local now=$EPOCHSECONDS
  _axle_sg_learn $now 0 /w '' 'cd /somewhere/far'
  _axle_sg_learn $now 0 /w '' 'cd /somewhere/near'
  PWD=/w _axle_ev_prev=''
  local -a reply
  _axle_sg_rank 'cd /some' 5; assert_eq ${#reply} 2 "both learned options"
  AXLE_SUGGEST_IGNORE='cd /somewhere/f*'
  _axle_sg_rank 'cd /some' 5; assert_eq "$reply" 'cd /somewhere/near' "ignored lines left out"
  AXLE_SUGGEST_IGNORE=''
  # completion: commands for the first word, paths after it
  mkdir -p "$T/files/my dir" && touch $T/files/notes.txt $T/files/.hidden
  cd $T/files
  AXLE_SUGGEST_STRATEGY=(completion)
  _axle_sg_find 'cat no';  assert_eq "$REPLY" 'cat notes.txt' "a file"
  _axle_sg_find 'ls my';   assert_eq "$REPLY" 'ls my\ dir/' "a folder, escaped, with /"
  _axle_sg_find 'cat .h';  assert_eq "$REPLY" 'cat .hidden' "hidden files when asked"
  _axle_sg_rank 'cat ' 5;  assert_eq ${#reply} 0 "nothing for an empty word"
  _axle_sg_find 'printen'; assert_eq "$REPLY" 'printenv' "a command name"
  AXLE_SUGGEST_STRATEGY=(smart)
  _axle_sg_find 'cat no';  assert_eq "$REPLY" '' "strategies can be turned off"
}

test_suggest_list_opens_on_demand() {
  # Drive the widgets in a real zle (zpty). Ctrl-X t records what's drawn after the line.
  # Each step waits for its result rather than sleeping a fixed time (CI machines are slow),
  # and Ctrl-T is avoided: it's the "status" key in macOS terminals.
  zmodload zsh/zpty 2>/dev/null || return 0
  local -i n=0
  # Keep reading the shell's screen output: unread, it fills the pty (only ~1 KB on macOS)
  # and the shell stops, waiting for someone to read it.
  _drain() { local chunk; while zpty -rt sg chunk 2>/dev/null; do :; done }
  _await() {   # wait up to 10 s for the record file to have $1 lines
    local -i i
    local -a lines
    for i in {1..100}; do
      _drain
      [[ -r $T/post ]] && lines=(${(f)"$(<$T/post)"}) && (( ${#lines} >= $1 )) && return 0
      sleep 0.1
    done
    fail "no answer from the shell (step $1)"
  }
  _k() { _drain; zpty -n -w sg "$1"; [[ $1 == *$'\x18t' ]] && _await $(( ++n )) }
  zpty sg "HOME=$HOME XDG_DATA_HOME=$XDG_DATA_HOME XDG_CACHE_HOME=$XDG_CACHE_HOME HISTFILE=$T/hist TERM=xterm zsh -f -i"
  zpty -w sg "PS1='> '; source $ROOT/axle.plugin.zsh; _axle_sg_ready=1; AXLE_SUGGEST_STRATEGY=(smart)"
  zpty -w sg "_axle_sg_learn \$EPOCHSECONDS 0 \$PWD '' 'echo alpha-one'; _axle_sg_learn \$EPOCHSECONDS 0 \$PWD '' 'echo alpha-two'"
  # (zle -R redraws first, as a person's pause between keys would: suggestions are made then.)
  zpty -w sg "_t() { zle -R; print -r -- \"[\${POSTDISPLAY//\$'\n'/|}]\" >> $T/post }; zle -N _t; bindkey '^Xt' _t"
  zpty -w sg ": > $T/post"            # ready: the shell has run everything above
  local -i i; for i in {1..100}; do _drain; [[ -e $T/post ]] && break; sleep 0.1; done
  [[ -e $T/post ]] || fail "the shell didn't start"
  _k $'echo al\x18t'                  # typed: only the ghost text
  _k $'\x0e\x18t'                     # Ctrl-N: the list opens
  _k $'p\x18t'                        # typing closes it
  _k $'\x15'; _k $'\x10\x18t'         # empty line, Ctrl-P: a history line, no suggestion
  zpty -w sg $'\x15exit'
  zpty -d sg 2>/dev/null
  local -a post=("${(@f)$(<$T/post)}")
  assert_eq "$post[1]" '[pha-two]' "only the inline suggestion at first"
  assert_eq "$post[2]" '[pha-one|    echo alpha-two|  ▸ echo alpha-one]' "Ctrl-N opens the list"
  assert_eq "$post[3]" '[ha-two]' "typing closes it"
  assert_eq "$post[4]" '[]' "nothing on a history line"
}

# axle top runs Axle's btop (with axle run's services folder for its Axle mode), else an
# installed btop, else says how to get one (127). Axle's btop, when built, has its options.
test_top_runs_btop() {
  setopt localoptions extendedglob
  load_tool
  mkdir -p $T/bin $T/empty $T/vendor
  print -r -- '#!/bin/sh
echo "btop $*" > "'$T'/btop.ran"' > $T/bin/btop
  cp $T/bin/btop $T/vendor/btop
  chmod +x $T/bin/btop $T/vendor/btop
  local -a saved=($path)
  typeset -g _axle_top_bin=$T/vendor/btop
  axle top -p 1 >/dev/null 2>&1
  assert_eq "$(<$T/btop.ran)" "btop --axle-dir ${XDG_STATE_HOME:-$HOME/.local/state}/axle/run/services -p 1" "Axle's btop"
  _axle_top_bin=$T/not-built
  path=($T/bin $saved)
  axle top -p 1 >/dev/null 2>&1
  assert_eq "$(<$T/btop.ran)" "btop -p 1" "an installed btop"
  path=($T/empty)
  local out; out=$(axle top 2>&1); local -i st=$?
  path=($saved)
  unset _axle_top_bin
  assert_eq $st 127 "neither"
  out=${out//$'\e'\[[0-9;]#m/}
  assert_contains "$out" "axle top runs btop, and there's none here"
  assert_contains "$out" "axle top --build"
  # Built (CI's btop job builds it): its Axle options.
  local built=$ROOT/vendor/btop/bin/btop
  if [[ -x $built ]]; then
    out=$($built --help 2>&1)
    assert_contains "$out" "--axle-dir"
    assert_contains "$out" "--axle-only"
  fi
  return 0
}

# Ctrl-→ / Alt-f: one word, and in a path one part at a time.
test_suggest_partial_accept_stops_at_slashes() {
  AXLE_MODULES=(suggest) load_tool
  _part() {   # _part <typed> <suggested>: what one partial accept leaves on the line
    BUFFER=$1 CURSOR=${#1}
    _axle_sg_list=("$2") _axle_sg_sel=1 _axle_sg_ghost=${2#$1}
    _axle_sg_take word; REPLY=$BUFFER
  }
  _part 'cd ' 'cd Projects/Mockingbird';  assert_eq "$REPLY" 'cd Projects/' "up to the slash"
  _part 'cd Projects/' 'cd Projects/Mockingbird'; assert_eq "$REPLY" 'cd Projects/Mockingbird' "then the next part"
  _part 'cat ' 'cat /etc/hosts';           assert_eq "$REPLY" 'cat /etc/' "a full path, part by part"
  _part 'cd ' 'cd ~/repos/axle';           assert_eq "$REPLY" 'cd ~/' "~ first"
  _part 'git' 'git commit -m "x"';         assert_eq "$REPLY" 'git commit' "a plain word, as before"
  _part 'ls' 'ls -la';                     assert_eq "$REPLY" 'ls -la' "an option, as before"
  _part 'open ' 'open https://example.com/a'; assert_eq "$REPLY" 'open https://' "a URL's //, together"
}

test_stats_project_through_a_symlink() {
  # The log has the path one way, the folder is reached another (macOS: /var is /private/var).
  load_tool; _week_fixture
  ln -s $T $T/../alias-of-work
  local out=$(cd $T/../alias-of-work/shop && _axle_cmd_stats --project 2>&1)
  assert_contains "$out" "9 commands" "from the other path, the same project"
  out=$(cd $T/../alias-of-work && _axle_cmd_stats --project shop 2>&1)
  assert_contains "$out" "9 commands" "a folder named from the other path"
}
