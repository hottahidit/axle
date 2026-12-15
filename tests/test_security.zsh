# Text from outside (history, files, status pages) must never be executed.

test_history_text_is_never_run() {
  setopt prompt_subst
  load_tool
  mkdir -p ${_axle_hist_file:h}
  printf '%s\t0\t0.10\t/tmp\t\techo $(touch %s/ran)\n' $EPOCHSECONDS $T > $_axle_hist_file
  _axle_cmd_history 5 >/dev/null
  _axle_cmd_stats >/dev/null
  # A folder whose name is a command, as a project (it's gone) and in every view.
  printf '%s\t0\t0.10\t%s\t\t%s\n' $EPOCHSECONDS "$T/\$(touch $T/ran)%F{red}/x" 'ls `touch '$T'/ran`' >> $_axle_hist_file
  _axle_cmd_stats >/dev/null; _axle_cmd_stats --week >/dev/null
  _axle_cmd_stats --project '$(touch' >/dev/null 2>&1
  # The weekly line, about a project named like that (the log needs to go back a week).
  { printf '%s\t0\t1.00\t/tmp\t\tls\n' $(( EPOCHSECONDS - 8 * 86400 )); cat $_axle_hist_file } > $T/h
  mv $T/h $_axle_hist_file; mkdir -p "$T/\$(touch $T/ran)"; mkrepo "$T/\$(touch $T/ran)"
  AXLE_WEEKLY=1 _axle_weekly_prompt >/dev/null
  [[ -e ${XDG_CACHE_HOME}/axle/weekly ]] || fail "the weekly line wasn't shown"
  [[ ! -e $T/ran ]] || fail "a recorded command was executed by axle history/stats"
}

test_venv_names_are_never_run() {
  setopt prompt_subst
  load_tool; load_theme
  mkdir -p $T/evil/.venv/bin
  print -l 'home = /usr/bin' "prompt = '\$(touch $T/ran)'" > $T/evil/.venv/pyvenv.cfg
  cd $T/evil; _axle_env_sync >/dev/null; _axle_scan_markers; _axle_render
  cd $T; _axle_env_sync >/dev/null
  [[ ! -e $T/ran ]] || fail "a venv's name was executed"
}

test_drop_text_is_never_run() {
  setopt prompt_subst
  load_theme
  $ROOT/tools/axle-drop evil "\$(touch $T/ran) \`touch $T/ran2\`"
  _axle_render
  print -rn -- "${(%)${(e)PROMPT}}" >/dev/null 2>&1      # what drawing the prompt does
  [[ ! -e $T/ran && ! -e $T/ran2 ]] || fail "drop text was executed"
}

test_history_text_never_reaches_arithmetic() {
  load_tool
  mkdir -p ${_axle_hist_file:h} $T/bin
  print -l '#!/bin/sh' "touch $T/ran" > $T/bin/axlepwn; chmod +x $T/bin/axlepwn
  path=($T/bin $path)
  # axle alias suggest counted it with count[$pre]++ inside (( )), which expands the key again.
  repeat 6 print -r -- "$EPOCHSECONDS"$'\t0\t1.00\t'$T$'\t\t''git status --short ${(e):-\$\(axlepwn\)}' >> $_axle_hist_file
  axle alias suggest </dev/null >/dev/null 2>&1
  [[ ! -e $T/ran ]] || fail "axle alias suggest ran history text"
  # Ctrl-R's loader: an empty folder field shifted the command into a field used in (( )).
  print -r -- "$EPOCHSECONDS"$'\t0\t1.00\t\t\t''path[$(axlepwn)1]' >> $_axle_hist_file
  print -r -- "$EPOCHSECONDS"$'\t0\t1.00\t'$T$'\t\tgit log' >> $_axle_hist_file
  _axle_sr_load >/dev/null 2>&1
  [[ ! -e $T/ran ]] || fail "Ctrl-R's history loader ran history text"
  (( ${_axle_sr_all[(Ie)git log]} )) || fail "a good line is still listed"
}

test_history_text_cannot_drive_the_terminal() {
  load_tool
  mkdir -p ${_axle_hist_file:h}
  local esc=$'\e]0;PWN\a\e[2J'
  repeat 3 print -r -- "$EPOCHSECONDS"$'\t1\t1.00\t'"$T/x${esc}y"$'\t\t'"make ${esc}" >> $_axle_hist_file
  local out="$(_axle_cmd_history 5; _axle_cmd_stats; _axle_cmd_stats --week)"
  nocolor "$out"
  [[ $REPLY != *[$'\e\a']* ]] || fail "control characters from history reached the terminal"
  assert_contains "$REPLY" "make ?]0;PWN??[2J" "shown, as ?"
}
