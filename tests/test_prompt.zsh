# The Benzene prompt: segments, alarms, layout.

_setup() {
  load_theme
  _axle_read_mem() { _axle_mem_used=40 }
  _axle_mem_used=40 _axle_detail=0
  cd $T
}

test_exec_shows_time_and_code() {
  _setup
  local out=''
  _axle_last_status=(0) _axle_elapsed=0.4;  REPLY=''; _axle_seg_exec; plain "$REPLY"; out+="[$REPLY]"
  _axle_last_status=(0) _axle_elapsed=2.21; REPLY=''; _axle_seg_exec; plain "$REPLY"; out+="[$REPLY]"
  _axle_last_status=(1) _axle_elapsed=0.03; REPLY=''; _axle_seg_exec; plain "$REPLY"; out+="[$REPLY]"
  _axle_last_status=(0 1 0) _axle_elapsed=1.2; REPLY=''; _axle_seg_exec; plain "$REPLY"; out+="[$REPLY]"
  assert_eq "$out" "[][2.21s][0.03s[1]][1.20s[0|1|0]]"
}

test_failure_is_a_red_alarm() {
  _setup
  _axle_last_status=(1) _axle_elapsed=0.1
  _axle_join 5 100 exec
  assert_contains "$REPLY" '%K{#f38ba8}' "red bubble background"
}

test_root_is_an_amber_alarm() {
  _setup
  _axle_uid=0
  _axle_join 5 100 context
  assert_contains "$REPLY" '%K{#fab387}' "amber bubble background"
}

test_production_contexts_alarm() {
  _setup
  AWS_PROFILE=staging; REPLY='' _axle_alarm=0; _axle_seg_aws
  assert_eq $_axle_alarm 0 "staging isn't production"
  AWS_PROFILE=Production; REPLY='' _axle_alarm=0; _axle_seg_aws
  assert_eq $_axle_alarm 1 "Production is (any case)"
}

test_top_line_fills_width_exactly() {
  _setup
  cd ~                                     # a short path, so everything can fit
  COLUMNS=100 _axle_detail=1 _axle_last_status=(1) _axle_elapsed=3
  _axle_render
  local top=${_axle_ps1%%$'\n'*}
  plain "$top"
  # The no-wrap guard escapes are zero-width; the visible line is COLUMNS - 1 wide.
  assert_eq ${(m)#REPLY} 99 "visible width of the expanded top line"
}

# Another tool's text before Benzene in PROMPT (nemc's light, conda's "(base) ") is
# counted, so the right side still ends at the edge instead of being cut off.
test_top_line_counts_text_before_it() {
  _setup
  cd ~
  typeset -g LIGHT='%F{yellow}●%f ' X=0
  PROMPT='${LIGHT}(base) '$PROMPT
  COLUMNS=100 _axle_detail=1 _axle_last_status=(1) _axle_elapsed=3
  _axle_render
  plain "$_axle_ps1"
  local top=${REPLY%%$'\n'*}
  assert_eq ${(m)#top} 90 "visible width after the 9 columns before it"
  local bottom=${REPLY#*$'\n'}
  assert_eq "${bottom[1,10]}" "         ╰" "the bottom line moves over, so ╰─ is under ╭─"
  # Nothing in the text before runs while measuring it.
  PROMPT='$(( X = 1 ))'$PROMPT
  _axle_render
  assert_eq $X 0 "the text before wasn't run"
}

test_axon_layout() {
  AXLE_VARIANT=axon load_theme
  _axle_read_mem() { _axle_mem_used=40 }
  mkrepo $T/repo && cd $T/repo && print x > f
  _axle_scan_markers; _axle_seg[git]=$(_axle_git_compute); _axle_git_pwd=$PWD
  _axle_last_status=(1) _axle_elapsed=0.1
  _axle_render
  plain "$_axle_ps1"
  assert_eq "$REPLY" "repo(main)* ✗1 \$ "
}

test_compact_past_line_has_time_and_folder() {
  _setup
  _axle_compact_line
  plain "$REPLY"
  assert_match "$REPLY" '[0-9][0-9]:[0-9][0-9]:[0-9][0-9] *' "starts with the time"
}

test_palettes_have_every_colour() {
  setopt extendedglob
  load_theme
  local p name
  local -a want=(${(ko)_axle_mocha}) roles
  _axle_load_palette; roles=(${(ko)_axle_c})
  source $ROOT/benzene/palettes.zsh
  for p in ${_axle_palette_names:#(mocha|classic)}; do
    (( ${(P)+${:-_axle_pal_$p}} )) || fail "no table for $p"
    local -A t=("${(@Pkv)${:-_axle_pal_$p}}")
    local -a got=(${(ko)t})
    assert_eq "$got" "$want" "$p has the same colour names as mocha"
    for name in $want; do
      [[ $t[$name] == \#[0-9a-f](#c6) ]] || fail "$p: $name isn't #rrggbb"
    done
    AXLE_PALETTE=$p; _axle_load_palette
    assert_eq "$AXLE_PALETTE" $p "$p is used"
    got=(${(ko)_axle_c})
    assert_eq "$got" "$roles" "$p gives every role"
  done
  # The setting offers exactly these; an unknown one is refused and nothing changes.
  [[ $_axle_settings[AXLE_PALETTE] == *"choice:${(j:,:)_axle_palette_names}|"* ]] 2>/dev/null ||
    { axle config get AXLE_PALETTE >/dev/null; [[ $_axle_settings[AXLE_PALETTE] == *"choice:${(j:,:)_axle_palette_names}|"* ]] } ||
    fail "the setting's choices aren't the palette list"
  AXLE_PALETTE=nord; _axle_load_palette
  axle palette nosuch 2>/dev/null && fail "an unknown palette is refused"
  assert_eq "$AXLE_PALETTE" nord "and the palette stays"
  AXLE_PALETTE=nosuch; _axle_load_palette 2>/dev/null
  assert_eq "$AXLE_PALETTE" mocha "an unknown one in the config: mocha"
}

test_configure_preview_follows_each_choice() {
  # The wizard's preview draws the highlighted option, not the one you had (alarm style,
  # AI dots, past commands, prompt character, colours).
  load_theme
  sed '/^trap _pv_cleanup EXIT$/d; /^_cf_main "\$@"$/d' $ROOT/lib/configure.zsh > $T/cf.zsh
  local out=$(
    export FORCE_COLOR=1 COLUMNS=100
    source $T/cf.zsh
    _pv_setup >/dev/null 2>&1 || exit 1
    show() { print -r -- "== $1"; _cf_preview ${=2} | sed -E 's/[0-9]{2}:[0-9]{2}(:[0-9]{2})?//g; s/ld [0-9.]+//g' }
    _cf[nerd]=0
    _cf[alarm]='1 0'; show alarm-blocks root;  _cf[alarm]='0 0'; show alarm-off root
    _cf[ai]=claude;   show ai-one ai-down;     _cf[ai]='claude openai'; show ai-two ai-down
    _cf_past=1
    _cf[transient]=1; show past-compact failed; _cf[transient]=0; show past-full failed
    _cf_past=0
    _cf[char]=λ;      show char-lambda clean
    _cf[palette]=mocha; show pal-mocha dirty;  _cf[palette]=nord; show pal-nord dirty
    _pv_cleanup
  )
  local -A f; local part
  for part in ${(s:== :)out}; do f[${part%%$'\n'*}]=${part#*$'\n'}; done
  local a b
  for a b in alarm-blocks alarm-off  ai-one ai-two  past-compact past-full  pal-mocha pal-nord; do
    [[ -n $f[$a] ]] || fail "no preview for $a"
    [[ $f[$a] != $f[$b] ]] || fail "the preview doesn't change between $a and $b"
  done
  assert_contains "$f[char-lambda]" "λ" "a chosen λ is drawn, not replaced"
}
