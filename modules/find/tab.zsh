# find: Tab as a fuzzy menu, the part loaded at the first Tab (see modules/find.zsh).

typeset -gi _axle_tab_capturing=0
typeset -ga _axle_tab_words _axle_tab_shows _axle_tab_ctx _axle_tab_grp _axle_tab_groups \
            _axle_tab_calls _axle_tab_ipre _axle_tab_pre _axle_tab_suf _axle_tab_isuf _axle_tab_pick

# --- capture ---------------------------------------------------------------------------

# Completion functions call compadd; while Axle captures, this records instead of adding.
compadd() {
  (( _axle_tab_capturing )) || { builtin compadd "$@"; return }
  local -A apre hpre dscrs oad grp
  local -a isfile opts expl skip
  zparseopts -E -a opts P:=apre p:=hpre d:=dscrs X+:=expl O:=oad A:=oad D:=oad f=isfile \
    i: S: s: I: x:=skip r: R: W: F: M+: E: q e Q n U C J:=grp V:=grp a=skip l=skip k=skip \
    o::=skip 1=skip 2=skip
  # (A completion function asking only which would match: let it.)
  (( ${#oad} )) && { builtin compadd "$@"; return }
  local -a hits disp
  (( ${#dscrs} )) && disp=("${(@P)${dscrs[-d]}}")
  builtin compadd -A hits -D disp "$@"
  local ret=$?
  (( ${#hits} )) || return ret
  # The group: its heading (-X, when a format style makes one), else its name (-J / -V).
  local g=${expl[-1]:-${grp[-J]:-${grp[-V]}}} i
  g=${${g//\%[BbUuSs]/}//\%[FfK]\{[^\}]#\}/}
  g=${${g//\%[FfK]/}//\%%/%}
  local -i gi=${_axle_tab_groups[(Ie)$g]}
  (( gi )) || { _axle_tab_groups+=("$g"); gi=${#_axle_tab_groups} }
  # This call's options, to add the chosen one again exactly so.
  opts+=("${(@kv)apre}" "${(@kv)hpre}" $isfile)
  _axle_tab_calls+=("${(pj:\1:)opts}")
  _axle_tab_ipre+=("$IPREFIX") _axle_tab_pre+=("$PREFIX") _axle_tab_suf+=("$SUFFIX") _axle_tab_isuf+=("$ISUFFIX")
  for (( i = 1; i <= ${#hits}; i++ )); do
    _axle_tab_words+=("${hits[i]}")
    _axle_tab_shows+=("${${disp[i]:-${hits[i]}}//[[:cntrl:]]/?}")
    _axle_tab_ctx+=(${#_axle_tab_calls}) _axle_tab_grp+=($gi)
  done
  # (One empty match tells zsh completion worked, so it tries no other completer.)
  builtin compadd -U -qS '' ''
}

_axle_tab_capture_fn() {
  _axle_tab_words=() _axle_tab_shows=() _axle_tab_ctx=() _axle_tab_grp=() _axle_tab_groups=()
  _axle_tab_calls=() _axle_tab_ipre=() _axle_tab_pre=() _axle_tab_suf=() _axle_tab_isuf=()
  _axle_tab_capturing=1
  { _main_complete } always { _axle_tab_capturing=0 }
  compstate[list]='' compstate[insert]=''          # (the line stays as it is)
}

# Add the chosen matches (_axle_tab_pick: their numbers) again, with their own options.
_axle_tab_insert_fn() {
  local i c
  local -a args
  # (Not "words": that's compsys's own.)
  local -A bycall                        # call -> its chosen words (one compadd per call)
  for i in $_axle_tab_pick; do bycall[$_axle_tab_ctx[i]]+="${_axle_tab_words[i]}"$'\0'; done
  for c in ${(k)bycall}; do
    args=("${(@ps:\1:)_axle_tab_calls[c]}"); [[ -n $args[1] ]] || args=()
    IPREFIX=$_axle_tab_ipre[c] PREFIX=$_axle_tab_pre[c] SUFFIX=$_axle_tab_suf[c] ISUFFIX=$_axle_tab_isuf[c]
    builtin compadd "${args[@]}" -Q -- "${(@0)${bycall[$c]%$'\0'}}"
  done
  compstate[list]=''
  if (( ${#_axle_tab_pick} == 1 )); then
    # (The space after it, as zsh adds; zsh takes it back for a folder's /.)
    compstate[insert]=1
    [[ $RBUFFER == ' '* ]] || compstate[insert]+=' '
  else
    compstate[insert]=unambiguous
  fi
}

# --- the menu ----------------------------------------------------------------------------

axle-tab() {
  setopt localoptions extendedglob
  # What Tab did before. Not zsh's completion (another plugin's Tab), or no compsys, or another
  # plugin's compadd in place: that, as before.
  local REPLY; _axle_tab_orig; local orig=$REPLY
  if (( ! AXLE_FIND_TAB || ! $+functions[_main_complete] )) || [[ $functions[compadd] != *_axle_tab_capturing* ]] ||
     [[ $orig != (expand-or-complete|complete-word|menu-complete|expand-or-complete-prefix|menu-expand-or-complete) ]]; then
    zle $orig; return
  fi
  (( $+functions[_axle_sg_clear] )) && _axle_sg_clear
  zle _axle_tab_capture
  local -i n=${#_axle_tab_words}
  if (( n == 0 )); then zle $orig; return; fi
  if (( n == 1 )); then _axle_tab_pick=(1); zle _axle_tab_insert; return; fi
  # A start they all share, longer than what's typed: that first (as zsh does).
  local before=$BUFFER
  _axle_tab_pick=({1..$n}); zle _axle_tab_insert
  [[ $BUFFER != $before ]] && return
  _axle_tab_menu
}

# Number of the chosen match (chosen; empty if closed), and the key that chose it (key).
# (Not REPLY: the matcher's helpers use it.)
_axle_tab_choose() {
  local query='' k2 k3 c
  local -i sel=1 top=1 rows=$AXLE_FIND_ROWS i j base s e g last nsel srow w2=$(( ${COLUMNS:-80} - 4 ))
  local accent=${_axle_c[accent]:-magenta} muted=${_axle_c[muted]:-244}
  local -a list rowsof marks
  local -A first                    # what's shown -> its match number
  local -a cands=()
  # What's shown is what's filtered; the same text twice (two groups) gets its group.
  for (( i = 1; i <= ${#_axle_tab_shows}; i++ )); do
    c=${_axle_tab_shows[i]}
    (( ${+first[$c]} )) && c+="  (${_axle_tab_groups[_axle_tab_grp[i]]})"
    (( ${+first[$c]} )) && continue
    first[$c]=$i; cands+=("$c")
  done
  local -i groups=${#_axle_tab_groups}
  local post
  chosen='' key=''
  _axle_fuzzy_reset                     # (a new list, whatever its size)
  while :; do
    _axle_fuzzy "$query" cands $(( sel + rows ))
    list=("${reply[@]}")
    # Rows: with nothing typed, under their group's heading (when there's more than one).
    rowsof=()
    if [[ -z $query ]] && (( groups > 1 )); then
      last=0
      for c in $list; do
        g=$_axle_tab_grp[first[$c]]
        (( g != last )) && rowsof+=("h${g}") && last=$g
        rowsof+=("i$c")
      done
    else
      for c in $list; do rowsof+=("i$c"); done
    fi
    # The selection counts matches; find its row.
    nsel=0 srow=0
    (( sel > ${#list} )) && sel=${#list}
    (( sel < 1 )) && sel=1
    for (( j = 1; j <= ${#rowsof}; j++ )); do
      [[ ${rowsof[j]} == i* ]] && (( ++nsel == sel )) && { srow=$j; break }
    done
    (( srow < top )) && top=$srow
    (( srow >= top + rows )) && top=$(( srow - rows + 1 ))
    (( top > 1 )) && [[ ${rowsof[top-1]} == h* ]] && (( srow - top + 2 <= rows )) && (( top-- ))
    (( top < 1 )) && top=1

    region_highlight=(${region_highlight:#*memo=axle-tab*})
    base=${#BUFFER}
    post=$'\n'"  ${query:+$query  · }${#list} of ${#cands}   type to filter · ↑↓ · Enter · Esc"
    region_highlight+=("$(( base + 1 )) $(( base + ${#post} )) fg=$muted,memo=axle-tab")
    for (( j = top; j < top + rows && j <= ${#rowsof}; j++ )); do
      if [[ ${rowsof[j]} == h* ]]; then
        s=$(( base + ${#post} + 1 ))
        post+=$'\n'"  ${${_axle_tab_groups[${rowsof[j]#h}]}[1,w2]}"
        region_highlight+=("$s $(( base + ${#post} )) fg=$muted,underline,memo=axle-tab")
        continue
      fi
      c=${rowsof[j]#i}
      (( ${#c} > w2 - 4 )) && c="${c[1,w2-5]}…"
      s=$(( base + ${#post} + 1 ))
      if (( j == srow )); then post+=$'\n'"  ▸ $c"; else post+=$'\n'"    $c"; fi
      (( j == srow )) && region_highlight+=("$s $(( base + ${#post} )) bold,memo=axle-tab")
      if [[ -n $query ]]; then
        _axle_fuzzy_marks "$query" "$c"
        for i in $reply; do
          region_highlight+=("$(( s + 3 + i )) $(( s + 4 + i )) fg=$accent,bold,memo=axle-tab")
        done
      fi
    done
    (( ${#list} )) || post+=$'\n'"    nothing matches"
    POSTDISPLAY=$post
    zle -R
    # (Tests: each drawing, to a file.)
    [[ -n $_axle_tab_trace ]] && print -r -- "${BUFFER}[${POSTDISPLAY//$'\n'/|}]" >> $_axle_tab_trace

    read -rsk key || break
    case $key in
      $'\r'|$'\n'|/) (( ${#list} )) && chosen=${first[${list[sel]}]}; break ;;
      $'\t')           (( ${#list} )) && (( sel = sel % ${#list} + 1 )) ;;
      $'\x0e')          (( sel++ )) ;;             # Ctrl-N
      $'\x10')          (( sel-- )) ;;             # Ctrl-P
      $'\x7f'|$'\b')    [[ -z $query ]] && break; query=${query[1,-2]} sel=1 top=1 ;;
      $'\x15')          query='' sel=1 top=1 ;;    # Ctrl-U
      $'\x07'|$'\x03')  break ;;                   # Ctrl-G / Ctrl-C
      $'\e')
        k2='' k3=''
        read -rsk -t 0.03 k2 && read -rsk -t 0.03 k3
        case $k2$k3 in
          '[A'|OA) (( sel-- )) ;;
          '[B'|OB) (( sel++ )) ;;
          '[Z')    (( sel = sel > 1 ? sel - 1 : ${#list} )) ;;   # Shift-Tab
          *) [[ -n $k2$k3 ]] && zle -U -- "$k2$k3"; break ;;     # Esc: close (a key typed
                                                                  # right after it still counts)
        esac ;;
      *) [[ $key == [[:print:]] ]] && query+=$key sel=1 top=1 ;;
    esac
  done
  POSTDISPLAY=''
  region_highlight=(${region_highlight:#*memo=axle-tab*})
}

_axle_tab_menu() {
  local key chosen
  _axle_tab_choose
  if [[ $chosen == <-> ]]; then
    _axle_tab_pick=($chosen); zle _axle_tab_insert
    # / on a folder: into it, and the menu again for what's inside.
    if [[ $key == / && $LBUFFER == */ ]]; then
      axle-tab
      return
    fi
  fi
  zle -R
}

# --- install -------------------------------------------------------------------------------

zle -C _axle_tab_capture complete-word _axle_tab_capture_fn
zle -C _axle_tab_insert  complete-word _axle_tab_insert_fn
