# Colour schemes for Benzene besides Catppuccin Mocha (benzene/nox.zsh) and classic. Read
# only when one of them is chosen (AXLE_PALETTE, `axle palette <name>`).
#
# Each is the same table of names as Mocha's, so every role (benzene/nox.zsh) keeps its
# meaning in every scheme: red is an error, blue is where you are, mauve is the frame. The
# values are each scheme's own published colours; where a scheme has fewer colours than
# the table has names, the nearest of its own fills in (it never gets one it doesn't have),
# so two names can share a colour.

# Catppuccin Macchiato, Frappé and Latte (the light one), https://catppuccin.com/palette
typeset -gA _axle_pal_macchiato=(
  rosewater '#f4dbd6'  flamingo '#f0c6c6'  pink '#f5bde6'  mauve '#c6a0f6'
  red '#ed8796'  maroon '#ee99a0'  peach '#f5a97f'  yellow '#eed49f'  green '#a6da95'
  teal '#8bd5ca'  sky '#91d7e3'  sapphire '#7dc4e4'  blue '#8aadf4'  lavender '#b7bdf8'
  overlay2 '#939ab7'  overlay1 '#8087a2'  overlay0 '#6e738d'  surface2 '#5b6078'
  surface1 '#494d64'  crust '#181926'  deepred '#d20f39'
)
typeset -gA _axle_pal_frappe=(
  rosewater '#f2d5cf'  flamingo '#eebebe'  pink '#f4b8e4'  mauve '#ca9ee6'
  red '#e78284'  maroon '#ea999c'  peach '#ef9f76'  yellow '#e5c890'  green '#a6d189'
  teal '#81c8be'  sky '#99d1db'  sapphire '#85c1dc'  blue '#8caaee'  lavender '#babbf1'
  overlay2 '#949cbb'  overlay1 '#838ba7'  overlay0 '#737994'  surface2 '#626880'
  surface1 '#51576d'  crust '#232634'  deepred '#d20f39'
)
# (Latte is for a light background: its quiet colours are light greys, its crust is near
# white, which is what the alarm pills' text needs on red.)
typeset -gA _axle_pal_latte=(
  rosewater '#dc8a78'  flamingo '#dd7878'  pink '#ea76cb'  mauve '#8839ef'
  red '#d20f39'  maroon '#e64553'  peach '#fe640b'  yellow '#df8e1d'  green '#40a02b'
  teal '#179299'  sky '#04a5e5'  sapphire '#209fb5'  blue '#1e66f5'  lavender '#7287fd'
  overlay2 '#7c7f93'  overlay1 '#8c8fa1'  overlay0 '#9ca0b0'  surface2 '#acb0be'
  surface1 '#bcc0cc'  crust '#dce0e8'  deepred '#e64553'
)

# Tokyo Night (night), https://github.com/folke/tokyonight.nvim
typeset -gA _axle_pal_tokyonight=(
  rosewater '#c0caf5'  flamingo '#ff9e64'  pink '#9d7cd8'  mauve '#bb9af7'
  red '#f7768e'  maroon '#db4b4b'  peach '#ff9e64'  yellow '#e0af68'  green '#9ece6a'
  teal '#73daca'  sky '#7dcfff'  sapphire '#2ac3de'  blue '#7aa2f7'  lavender '#89ddff'
  overlay2 '#a9b1d6'  overlay1 '#737aa2'  overlay0 '#565f89'  surface2 '#414868'
  surface1 '#3b4261'  crust '#16161e'  deepred '#db4b4b'
)

# Gruvbox (dark), https://github.com/morhetz/gruvbox
typeset -gA _axle_pal_gruvbox=(
  rosewater '#ebdbb2'  flamingo '#d65d0e'  pink '#b16286'  mauve '#d3869b'
  red '#fb4934'  maroon '#cc241d'  peach '#fe8019'  yellow '#fabd2f'  green '#b8bb26'
  teal '#689d6a'  sky '#8ec07c'  sapphire '#458588'  blue '#83a598'  lavender '#bdae93'
  overlay2 '#a89984'  overlay1 '#928374'  overlay0 '#7c6f64'  surface2 '#665c54'
  surface1 '#504945'  crust '#1d2021'  deepred '#9d0006'
)

# Rosé Pine (main), https://rosepinetheme.com/palette — eight colours of its own: love
# for red, gold for orange and yellow, pine and foam for green and blue, iris for purple.
typeset -gA _axle_pal_rosepine=(
  rosewater '#ebbcba'  flamingo '#ebbcba'  pink '#ebbcba'  mauve '#c4a7e7'
  red '#eb6f92'  maroon '#eb6f92'  peach '#f6c177'  yellow '#f6c177'  green '#31748f'
  teal '#9ccfd8'  sky '#9ccfd8'  sapphire '#31748f'  blue '#9ccfd8'  lavender '#c4a7e7'
  overlay2 '#908caa'  overlay1 '#908caa'  overlay0 '#6e6a86'  surface2 '#524f67'
  surface1 '#403d52'  crust '#191724'  deepred '#b4637a'
)

# Nord, https://www.nordtheme.com/docs/colors-and-palettes
typeset -gA _axle_pal_nord=(
  rosewater '#d8dee9'  flamingo '#d08770'  pink '#b48ead'  mauve '#b48ead'
  red '#bf616a'  maroon '#bf616a'  peach '#d08770'  yellow '#ebcb8b'  green '#a3be8c'
  teal '#8fbcbb'  sky '#88c0d0'  sapphire '#5e81ac'  blue '#81a1c1'  lavender '#e5e9f0'
  overlay2 '#d8dee9'  overlay1 '#616e88'  overlay0 '#4c566a'  surface2 '#4c566a'
  surface1 '#434c5e'  crust '#2e3440'  deepred '#bf616a'
)
