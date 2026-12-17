# The fuzzy matcher (lib/fuzzy.zsh).

_fz() { _axle_fuzzy "$@"; REPLY=${(j:|:)reply} }

test_fuzzy_ranks_in_tiers() {
  load_tool
  local -a c=(README.md lib/b_a_r.txt src/foobar.py barn/x.py docs/BAR.md src/bar.py xbxaxr bar)
  _fz bar c
  # name is it, name starts with it (list order), word start, together, word starts, in order
  assert_eq "$REPLY" "bar|docs/BAR.md|src/bar.py|barn/x.py|src/foobar.py|lib/b_a_r.txt|xbxaxr" "tiers"
  local -a g=('go cover' 'git checkout main' 'gcc -o main')
  _fz gcm g
  assert_eq "$REPLY" "git checkout main|gcc -o main" "each letter at a word start first"
  local -a n=(lib/pyproject/x.toml src/py.toml docs/python/notes)
  _fz pyt n
  assert_eq "$REPLY" "docs/python/notes|lib/pyproject/x.toml|src/py.toml" "together before in order"
}

test_fuzzy_case_words_and_odd_characters() {
  load_tool
  local -a c=(Makefile makefile.bak src/MAKE notes)
  _fz make c;  assert_eq "$REPLY" "src/MAKE|Makefile|makefile.bak" "lower case: either case"
  _fz Make c;  assert_eq "$REPLY" "Makefile" "a capital: case-sensitive"
  local -a w=(src/api/routes.py src/web/routes.ts api/models.py)
  _fz 'api rou' w; assert_eq "$REPLY" "src/api/routes.py" "every word matches"
  _fz '  ' w; assert_eq "${#reply}" 3 "no query: everything"
  local -a odd=('a]b' 'a^b' 'a\b' 'a*b' 'a[b' 'a(b)' 'a#b' 'a~b' 'a|b' 'a%b' plain)
  local q
  for q in ']' '^' '\' '*' '[' '(' '#' '~' '|' '%'; do
    _fz "$q" odd
    assert_eq "$REPLY" "a${q}b${${(M)q:#\(}:+)}" "a query of $q matches it literally"
  done
  cd $T
  _fz '*(e:touch ran:)' odd; _fz '(#i)x' odd; _fz '[^a]' odd
  [[ ! -e $T/ran ]] || fail "a query ran as a glob qualifier"
}

test_fuzzy_first_n_and_typing_on() {
  load_tool
  local -a c=()
  local i
  for i in {1..400}; do c+=("src/mod$i/file$(( i % 7 )).py" "docs/page$i.md" "lib/m$i/util.zsh"); done
  c+=(src/mod1/file1.py)                                  # (listed twice: shown once)
  local q full
  for q in m mo f1 util p.m 'src f'; do
    _axle_fuzzy_reset; _axle_fuzzy "$q" c; full=("${reply[@]}")
    _axle_fuzzy_reset; _axle_fuzzy "$q" c 25
    assert_eq "${(j:|:)reply[1,25]}" "${(j:|:)full[1,25]}" "the first 25 for '$q'"
    assert_eq "${(j:|:)${(o)reply}}" "${(j:|:)${(o)full}}" "the same matches for '$q'"
  done
  # Typing on narrows the last result; it must match a fresh search, also when the list
  # changes or the query shrinks.
  _axle_fuzzy_reset
  for q in u ut uti util util.z; do _axle_fuzzy "$q" c; done
  full=("${reply[@]}"); _axle_fuzzy_reset; _axle_fuzzy util.z c
  assert_eq "${(j:|:)full}" "${(j:|:)reply}" "typing on = searching afresh"
  c+=(lib/new/util.zsh); _axle_fuzzy util.zs c
  (( ${reply[(Ie)lib/new/util.zsh]} )) || fail "a longer list is searched again"
  _axle_fuzzy ut c; (( ${#reply} > 400 )) || fail "a shorter query is searched again"
  _axle_fuzzy U c; local -i upper=${#reply}; _axle_fuzzy Ut c
  (( upper >= ${#reply} )) && _axle_fuzzy ut c
  (( ${#reply} > 400 )) || fail "smart case doesn't reuse a case-sensitive result"
}

test_fuzzy_marks_and_show() {
  load_tool
  _axle_fuzzy_marks bar src/foobar.py;      assert_eq "$reply" "8 9 10" "together, in the name"
  _axle_fuzzy_marks src src/srcs/x;          assert_eq "$reply" "1 2 3" "together, at a word start"
  _axle_fuzzy_marks gcm 'git checkout main'; assert_eq "$reply" "1 5 14" "word starts"
  _axle_fuzzy_marks sbr src/bar.py;          assert_eq "$reply" "1 5 7" "in order, word starts where they fit"
  _axle_fuzzy_marks ac 'a/x/abc';            assert_eq "$reply" "5 7" "in the name when it fits there"
  _axle_fuzzy_marks 'api rou' src/api/routes.py; assert_eq "$reply" "5 6 7 9 10 11" "every word"
  _axle_fuzzy_marks zz abc;                  assert_eq "$reply" "" "no match: nothing"
  _axle_fuzzy_show ab $'a%b\e[2J'
  [[ $REPLY != *$'\e'* ]] || fail "control characters are shown as ?"
  plain "$REPLY"; assert_eq "$REPLY" "a%b?[2J" "% kept as text"
}

test_fuzzy_with_fzf() {
  load_tool
  mkdir -p $T/bin
  # A stand-in for fzf: says how it was called, and returns two of the candidates.
  print -rl '#!/bin/sh' "printf '%s\n' \"\$*\" > $T/args" "printf 'src/bar.py\\000two words\\000'" > $T/bin/fzf
  chmod +x $T/bin/fzf
  path=($T/bin $path); rehash
  local -a c=(src/bar.py 'two words' other)
  AXLE_FUZZY=fzf; _fz bar c
  assert_eq "$REPLY" "src/bar.py|two words" "fzf ranks"
  assert_contains "$(<$T/args)" "--filter=bar" "asked for a filter"
  AXLE_FUZZY=auto; _fz bar c; assert_eq "$REPLY" "src/bar.py|two words" "auto: fzf when installed"
  path=(${path:#$T/bin}); rehash
  AXLE_FUZZY=auto; _fz bar c; assert_eq "$REPLY" "src/bar.py" "auto: Axle's own without it"
}

test_fuzzy_speed() {
  load_tool
  zmodload zsh/datetime
  local -a c=() words=(src lib docs api web core util test model view main index)
  local i
  for i in {1..5000}; do
    c+=("${words[i % 12 + 1]}/${words[i % 7 + 1]}$i/${words[i % 5 + 3]}_$(( i % 97 )).${${:-py ts md zsh}[i % 4 * 3 + 1, i % 4 * 3 + 2]}")
  done
  # Typing a word, as the pickers will: the first 50 ranked (a screen), every key timed.
  local -F t0 worst=0 took
  local q
  _axle_fuzzy_reset
  for q in m mo mod mode model; do
    t0=$EPOCHREALTIME; _axle_fuzzy $q c 50; took=$(( (EPOCHREALTIME - t0) * 1000 ))
    (( took > worst )) && worst=$took
  done
  # The budget is 15 ms on a desktop; CI machines are slower, so the test allows 4×.
  (( worst < 60 )) || fail "a keystroke took ${worst} ms with 5,000 candidates"
}
