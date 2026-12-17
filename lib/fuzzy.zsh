# The fuzzy matcher, shared by everything that filters a list as you type (Tab, files,
# folders, history, pickers). Loaded when first used.
#
#   _axle_fuzzy <query> <array name> [n]
#                                      reply = the matches, best first (with n: the first n
#                                      ranked, the rest after them in the list's order)
#   _axle_fuzzy_marks <query> <text>   reply = which characters matched (1-based), for
#                                      highlighting the rows that are shown
#   _axle_fuzzy_show <query> <text>    REPLY = the text for _axle_printp, matches in bold
#                                      accent (outside text: % escaped, control chars as ?)
#   _axle_fuzzy_reset                  forget the last result (the list changed)
#
# A query matches when its letters appear in order. Lower case matches either case; a
# capital in the query makes it case-sensitive (smart case). Words separated by spaces must
# all match, in any order; the last one ranks.
#
# Ranking, best first, in tiers; within a tier the list keeps its own order (the caller's:
# frecency, recency), so the matcher adds no opinion of its own there:
#   1. the name is the query            (a name: the part after the last /)
#   2. the name starts with it
#   3. a word starts with it            (after / - _ . space, or at the start)
#   4. it's in there, letters together
#   5. each letter starts a word        (gcm → git checkout main)
#   6. all its letters are in the name
#   7. the rest: letters in order anywhere
#
# Speed: each step is one zsh pattern over the whole list, run inside zsh (no loop per
# candidate): about 3 ms for 5,000 candidates. The fuzzy pattern never backtracks
# ([^a]#a[^b]#b...). Typing on extends the query, and then only the last matches are
# filtered again.
#
# A candidate listed twice is shown once.
#
# AXLE_FUZZY: axle (default), fzf (fzf --filter ranks; it must be installed), auto (fzf
# when installed).

typeset -g  _axle_fz_src='' _axle_fz_q='' _axle_fz_ci=''
typeset -gi _axle_fz_n=-1
typeset -ga _axle_fz_m=()

_axle_fuzzy_reset() { _axle_fz_src='' _axle_fz_q='' _axle_fz_ci='' _axle_fz_n=-1 _axle_fz_m=() }

# Letters in order, without backtracking: [^a]#a[^b]#b...  (REPLY; pattern chars quoted).
# <not> adds characters no letter may skip over (/ keeps it inside a name).
_axle_fuzzy_seq() {
  local c out='' i
  for (( i = 1; i <= ${#1}; i++ )); do
    c=${(b)1[i]}
    out+="[^$2$c]#$c"
  done
  REPLY=$out
}

_axle_fuzzy() {
  setopt localoptions extendedglob noshwordsplit
  local query=${1##[[:space:]]#} name=$2 ci='(#i)' t pat
  local -i want=${3:-0} size=${(P)#name}
  query=${query%%[[:space:]]#}
  local -a terms=(${=query})
  reply=()
  if (( ! ${#terms} )); then
    reply=("${(@P)name}"); return 0
  fi
  [[ $query == *[[:upper:]]* ]] && ci=''
  local mode=${AXLE_FUZZY:-axle}
  [[ $mode == auto ]] && { (( $+commands[fzf] )) && mode=fzf || mode=axle }
  if [[ $mode == fzf ]] && (( $+commands[fzf] )); then
    # (NUL-separated: a candidate may hold anything but NUL.)
    reply=("${(@0)$(print -rn -- "${(@pj:\0:)${(@P)name}}" | command fzf --read0 --print0 --filter="$query" 2>/dev/null)}")
    reply=("${(@)reply:#}")
    return 0
  fi

  # Matches: from the last result when the query only grew (same list, same case).
  local -a m
  if [[ -n $_axle_fz_q && $name == $_axle_fz_src && $query == ${_axle_fz_q}* && $ci == $_axle_fz_ci ]] &&
     (( size == _axle_fz_n )); then
    m=("${_axle_fz_m[@]}")
  else
    m=("${(@P)name}")
  fi
  for t in $terms; do
    _axle_fuzzy_seq $t
    pat="$ci$REPLY*"
    m=("${(@M)m:#${~pat}}")
  done
  _axle_fz_src=$name _axle_fz_n=$size _axle_fz_q=$query _axle_fz_ci=$ci _axle_fz_m=("${m[@]}")

  # Ranked by the last word.
  local q=${terms[-1]} qq=${(b)terms[-1]} sep='[^[:alnum:]]' acro='' inname i
  local -a tier pats
  for (( i = 1; i <= ${#q}; i++ )); do acro+="(|*$sep)${(b)q[i]}"; done
  _axle_fuzzy_seq $q /; inname="(|*/)${REPLY}[^/]#"
  pats=(
    "$ci(|*/)$qq"                        # 1. the name is the query
    "$ci(|*/)${qq}[^/]#"                 # 2. the name starts with it
    "$ci(|*$sep)$qq*"                    # 3. a word starts with it
  )
  # (One letter: "together" and "word starts" are tiers 4 and 3 again, and every match
  # has it in the name or not: the in-name tier is the last that sorts anything.)
  (( ${#q} > 1 )) && pats+=("$ci*$qq*" "$ci$acro*")   # 4. letters together, 5. word starts
  pats+=("$ci$inname")                   # 6. all in the name
  if (( want )); then
    # Only the first <want> are ranked: each tier's matches are found one at a time from
    # where the last one was (a scan in C that stops early, no array of every match).
    local -A placed
    local -i at total=${#m}
    for pat in $pats; do
      at=0
      while (( ${#reply} < want )); do
        at=${m[(ib:at+1:)${~pat}]}
        (( at <= total )) || break
        (( ${+placed[${m[at]}]} )) && continue
        placed[${m[at]}]=1
        reply+=("${m[at]}")
      done
      (( ${#reply} < want )) || break
    done
  else
    for pat in $pats; do
      (( ${#m} )) || break
      tier=("${(@M)m:#${~pat}}")
      (( ${#tier} )) || continue
      reply+=("${tier[@]}")
      m=("${(@)m:|tier}")                # (the rest: a set difference, cheaper than a pattern)
    done
  fi
  # The rest, in the list's order.
  (( want && ${#reply} )) && m=("${(@)m:|reply}")
  reply+=("${m[@]}")
  (( want )) || reply=("${(@u)reply}")   # (a candidate listed twice is shown once)
  return 0
}

# Which characters of <text> to highlight for <query> (reply: 1-based positions, sorted).
# Letters together: in the name if they're there, else preferably at a word start. Letters
# apart: each at a word start where that still leaves room for the rest, else the first
# place it fits; inside the name when the whole word fits there.
_axle_fuzzy_marks() {
  setopt localoptions extendedglob
  local query=${1##[[:space:]]#} text=$2 q ch
  query=${query%%[[:space:]]#}
  reply=()
  [[ -n $query ]] || return 0
  [[ $query == *[[:upper:]]* ]] || { query=${(L)query} text=${(L)text} }
  local -a out last
  local -i len=${#text} base i j k n at
  # Where the name starts (after the last /; a trailing / belongs to the name).
  local trimmed=${text%/}
  local -i name=$(( ${#trimmed} - ${#${trimmed##*/}} ))
  for q in ${=query}; do
    n=${#q} at=0
    # Letters together.
    if [[ ${text[name+1,-1]} == *${(b)q}* ]]; then
      i=${text[name+1,-1][(i)${(b)q}]}; at=$(( name + i ))
    fi
    if (( ! at )); then
      for (( i = 1; i + n - 1 <= len; i++ )); do
        [[ ${text[i,i+n-1]} == $q ]] || continue
        (( at )) || at=$i
        if (( i == 1 )) || [[ ${text[i-1]} != [[:alnum:]] ]]; then at=$i; break; fi
      done
    fi
    if (( at )); then
      for (( k = 0; k < n; k++ )); do out+=($(( at + k ))); done
      continue
    fi
    # Letters apart. The latest place each letter can go (backwards), then forwards: the
    # first word start up to there, else the first fit.
    _axle_fuzzy_seq $q /
    base=0
    [[ ${text[name+1,-1]} == ${~REPLY}* ]] && base=$name
    last=() j=$len
    local -i placed=0
    for (( k = n; k >= 1; k-- )); do
      for (( i = j; i > base; i-- )); do [[ ${text[i]} == ${q[k]} ]] && break; done
      (( i > base )) || break
      last[k]=$i; j=$(( i - 1 )); (( placed++ ))
    done
    (( placed == n )) || continue                   # (no match: nothing to mark)
    j=$(( base + 1 ))
    for (( k = 1; k <= n; k++ )); do
      at=0
      for (( i = j; i <= last[k]; i++ )); do
        [[ ${text[i]} == ${q[k]} ]] || continue
        (( at )) || at=$i
        if (( i == 1 )) || [[ ${text[i-1]} != [[:alnum:]] ]]; then at=$i; break; fi
      done
      out+=($at); j=$(( at + 1 ))
    done
  done
  reply=(${(nu)out})
}

# <text> for _axle_printp with the matched characters in bold accent (REPLY).
_axle_fuzzy_show() {
  local text=${2//[[:cntrl:]]/?} out='' ch on="%B%F{${_axle_c[accent]:-magenta}}" off='%f%b'
  local -i i
  _axle_fuzzy_marks "$1" "$text"
  local -A hit; for i in $reply; do hit[$i]=1; done
  for (( i = 1; i <= ${#text}; i++ )); do
    ch=${text[i]}; [[ $ch == '%' ]] && ch='%%'
    (( ${+hit[$i]} )) && out+="$on$ch$off" || out+=$ch
  done
  REPLY=$out
}
