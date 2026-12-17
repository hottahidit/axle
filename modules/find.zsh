# find: Tab completion as a fuzzy menu (type to filter)
#
# Tab asks zsh for its own completions (so every command's completion works, with its
# descriptions and groups), then:
#   nothing        zsh's own Tab (it says so, or corrects)
#   one            completed directly, as always
#   a common start it's inserted first, as zsh does; Tab again opens the menu
#   several        a menu under the line: type to filter (fuzzy, lib/fuzzy.zsh), ↑/↓ or
#                  Tab/Shift-Tab to move, Enter to choose, / to choose a folder and go on
#                  into it, Esc to close
#
# How: a completion widget runs zsh's completion with compadd wrapped, which records each
# match with the exact options it was added with (prefixes, suffixes, quoting) and adds
# nothing. The menu runs in a normal widget. The chosen match is added again by a second
# completion widget with its own options, so zsh inserts it exactly as it would have.
# (The technique fzf-tab uses; Axle steps aside when fzf-tab is loaded.)
#
#   AXLE_FIND_TAB=1      0 = Tab stays zsh's own
#   AXLE_FIND_ROWS=10    rows in the menu

: ${AXLE_FIND_TAB:=1} ${AXLE_FIND_ROWS:=10}

# What Tab did before Axle took it (found at the first Tab, from the keymap's saved copy).
typeset -gA _axle_tab_origs
_axle_tab_orig() {
  local km=${KEYMAP:-main} w
  # (main is another name for emacs or viins: which one, from bindkey -lL.)
  [[ $km == main ]] && km=${${(M)${(f)"$(bindkey -lL main 2>/dev/null)"}:#bindkey -A *}[(w)3]:-emacs}
  if (( ! ${+_axle_tab_origs[$km]} )); then
    w=${${(z)"$(bindkey -M axle-orig-$km '^I' 2>/dev/null)"}[2]}
    _axle_tab_origs[$km]=${w:-expand-or-complete}
  fi
  REPLY=$_axle_tab_origs[$km]
}

# The menu itself loads at the first Tab.
_axle_lazy modules/find/tab.zsh axle-tab

# Not with fzf-tab, which does the same in its own way.
if (( $+builtins[zle] && AXLE_FIND_TAB )) && (( ! $+functions[fzf-tab-complete] )); then
  zle -N axle-tab
  zmodload zsh/zleparameter 2>/dev/null
  () {
    local km
    for km in emacs viins; do
      # A copy of the keymap before anything is rebound, once (as the suggest module does).
      (( ${keymaps[(Ie)axle-orig-$km]} )) || bindkey -N axle-orig-$km $km
      bindkey -M $km '^I' axle-tab
    done
  }
fi
