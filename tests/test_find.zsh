# find: Tab completion as a fuzzy menu (modules/find.zsh), driven in a real zle (zpty).

# Start a shell with compinit and the find module: _tab_start [setup before Axle] [after]
# Then:  _line <keys>   type keys, then record the line (LINE[...] in $T/trace)
#        _menu <keys>   type keys into the open menu; wait until it has drawn again
# Every drawing of the menu is recorded too: line[|header|rows...]
_tab_start() {
  zmodload zsh/zpty 2>/dev/null || return 1
  mkdir -p $T/w/src/sub $T/w/docs
  touch $T/w/src/{alpha.py,beta.py,'with space.txt'} $T/w/src/sub/deep.md $T/w/apple $T/w/apricot
  : > $T/trace
  typeset -gi _tn=0
  zpty tb "HOME=$HOME XDG_DATA_HOME=$XDG_DATA_HOME XDG_CACHE_HOME=$XDG_CACHE_HOME HISTFILE=$T/hist TERM=xterm zsh -f -i"
  # Each line waited for, and the shell's output read meanwhile: on macOS the pty's buffer
  # is small, and a shell that can't write its echo stops reading (both sides then wait).
  _tab_cmd "PS1='> '; cd $T/w; autoload -Uz compinit; compinit -u -D; ${1:-:}" || return 1
  _tab_cmd "AXLE_MODULES=(${AXLE_TEST_MODULES:-find}); source $ROOT/axle.plugin.zsh; _axle_tab_trace=$T/trace; ${2:-:}" || return 1
  _tab_cmd "_t() { print -r -- \"LINE[\$BUFFER]\" >> $T/trace; : > $T/done.\$1 }" || return 1
  _tab_cmd "for i in {1..30}; do eval \"_t\$i() { _t \$i }\"; zle -N _t\$i; bindkey \"^X\$i\" _t\$i; done" || return 1
}
typeset -gi _tab_setup=0
_tab_cmd() {
  _tab_drain
  zpty -w tb "$1; : > $T/setup.$(( ++_tab_setup ))"
  _tab_wait setup.$_tab_setup
}
_tab_drain() { local chunk; while zpty -rt tb chunk 2>/dev/null; do :; done }
_tab_wait() {  # <n> (waits for $T/done.<n>) or setup.<n>
  local -i i
  local f=$T/done.$1; [[ $1 == setup.* ]] && f=$T/$1
  for i in {1..400}; do _tab_drain; [[ -e $f ]] && return 0; sleep 0.05; done
  fail "no answer from the shell (step $1)"; return 1
}
_line() { _tab_drain; zpty -n -w tb "$1"; (( ++_tn )); zpty -n -w tb $'\x18'$_tn; _tab_wait $_tn }
_menu() {
  # Letters one at a time, each waited for (an escape sequence is one key).
  if [[ $1 != $'\e'* ]] && (( ${#1} > 1 )); then
    local k; for k in ${(s::)1}; do _menu $k; done; return
  fi
  # (Lines counted through an array: ${#${(f)...}} of one line counts its characters.)
  local -a seen=("${(@f)$(<$T/trace)}")
  local -i before=${#seen} i
  _tab_drain; zpty -n -w tb "$1"
  for i in {1..400}; do
    _tab_drain; seen=("${(@f)$(<$T/trace)}"); (( ${#seen} > before )) && return 0; sleep 0.025
  done
  fail "the menu didn't draw after ${(q+)1} (trace: ${(q+)"$(<$T/trace)"})"
}
_tab_end() { _tab_drain; zpty -n -w tb $'\x15exit\r'; _tab_drain; zpty -d tb 2>/dev/null; trace=("${(@f)$(<$T/trace)}") }

test_tab_completes_one_directly_and_a_shared_start_first() {
  _tab_start 'tfb_fn() {}; tfa_fn() {}; alias tfa_al=true' || return 0
  _line $'tfb\t'                          # one: completed, with the space after it
  _line $'\x15ls src/al\t'                # one file
  _line $'\x15ls sr\t'                    # one folder: its / and no space
  _line $'\x15tfa\t'                      # a start both share: that first
  _menu $'\t'                             # then the menu
  _line $'\e'                             # Esc: closed, the line as it was
  _tab_end
  local -a lines=(${(M)trace:#LINE*})
  assert_eq "${(j:|:)lines}" 'LINE[tfb_fn ]|LINE[ls src/alpha.py ]|LINE[ls src/]|LINE[tfa_]|LINE[tfa_]'
  assert_match "${trace[(r)tfa_\[*]}" '*2 of 2*tfa_*fn*tfa_al*' "the menu lists both"
}

test_tab_menu_filters_moves_and_chooses() {
  _tab_start "_tfx() { _arguments '--alpha[the first one]' '--almost[the second]' '--beta[another]' }; tfx() {}; compdef _tfx tfx" || return 0
  _line $'tfx --'; _menu $'\t'            # options, with their descriptions
  _menu al                                # typed: filtered
  _menu $'\x1b[B'                         # ↓
  _line $'\r'                             # Enter: the chosen one, then a space
  _line $'\x15tfx --'; _menu $'\t'; _menu $'\x1b[Z'; _line $'\r'    # Shift-Tab wraps to the last
  _line $'\x15ls src/'; _menu $'\t'; _menu su
  _line '/'                               # / on a folder: into it (one file there: completed)
  _line $'\x15ls '; _menu $'\t'; _menu zz; _menu $'\x7f'; _menu $'\x7f'
  _line $'\x7f'                           # Backspace with nothing typed: closed
  _tab_end
  local -a draws=(${trace:#LINE*}) lines=(${(M)trace:#LINE*})
  assert_contains "$draws[1]" '|  ▸ --alpha   -- the first one|    --almost  -- the second|' "descriptions"
  local al=${draws[(r)*\|  al  · *]}
  assert_contains "$al" '|  al  · 2 of 3 ' "the filter and the count"
  assert_not_match "$al" '*--beta*' "filtered out"
  assert_eq "${(j:|:)lines}" 'LINE[tfx --]|LINE[tfx --almost ]|LINE[tfx --]|LINE[tfx --beta ]|LINE[ls src/]|LINE[ls src/sub/deep.md ]|LINE[ls ]|LINE[ls ]'
}

test_tab_menu_groups() {
  _tab_start "tfa_fn() {}; alias tfa_al=true; zstyle ':completion:*:descriptions' format '%B%d%b'; zstyle ':completion:*' group-name ''" || return 0
  _line 'tfa_'; _menu $'\t'
  _menu fn                                # filtered: one list, no headings
  _line $'\e'
  _tab_end
  assert_eq "${trace[2]}" 'tfa_[|  2 of 2   type to filter · ↑↓ · Enter · Esc|  shell function|  ▸ tfa_fn|  alias|    tfa_al]' "under their headings"
  assert_eq "${trace[4]}" 'tfa_[|  fn  · 1 of 2   type to filter · ↑↓ · Enter · Esc|  ▸ tfa_fn]' "filtered"
}

test_tab_steps_aside() {
  # fzf-tab loaded first: Tab stays its own.
  _tab_start "fzf-tab-complete() {}" || return 0
  : > $T/done.k; zpty -w tb "[[ \$(bindkey '^I') == *axle-tab ]] && print -r -- taken > $T/bound; : > $T/done.k"
  _tab_wait k
  zpty -w tb "AXLE_FIND_TAB=0"
  _line $'\x15tfn_never\t'               # (off: zsh's own Tab, which finds nothing)
  _tab_end
  [[ ! -e $T/bound ]] || fail "Tab taken although fzf-tab is loaded"
}

test_tab_text_is_never_run() {
  # File names are outside text: shown and inserted, never run or expanded.
  _tab_start || return 0
  touch "$T/w/src/\$(touch ran)" "$T/w/src/%F{red}x"$'\e[2J'
  _line $'\x15ls src/'; _menu $'\t'; _menu $'\x1b[B'; _line $'\r'
  _tab_end
  [[ ! -e $T/w/ran && ! -e $T/w/src/ran ]] || fail "a file name was run"
  [[ ${(j::)trace} != *$'\e'* ]] || fail "control characters reached the menu"
}

test_tab_keeps_another_plugins_tab() {
  # Tab bound to something else before Axle: that keeps running.
  _tab_start "my-tab() { print -r -- mine >> $T/mine }; zle -N my-tab; bindkey '^I' my-tab" || return 0
  _line $'ls ap\t'
  _tab_end
  [[ -e $T/mine ]] || fail "the other plugin's Tab didn't run"
}

test_tab_menu_in_vi_mode() {
  _tab_start "bindkey -v" || return 0
  _line 'ls ap'; _menu $'\t'; _line $'\r'
  _tab_end
  local -a lines=(${(M)trace:#LINE*})
  assert_eq "${(j:|:)lines}" 'LINE[ls ap]|LINE[ls apple ]' "vi insert mode"
}
