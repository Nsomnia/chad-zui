# src/ui/theme/presets/modern_dark.zsh — Modern gum-inspired dark palette.
emulate -L zsh
setopt localoptions

# modern_dark_theme — populate ZTUI_THEME / ZTUI_THEME_ATTR with a
# gum-inspired dark palette using 256-colour integers (all 0-254):
# near-black background, light-grey text, hot-pink accent (205) for
# titles and focus, muted grey for dim text and borders.
modern_dark_theme() {
  emulate -L zsh
  setopt localoptions
  ZTUI_THEME=(
    window      252/234
    title       205/234
    text        252/234
    dim         240/234
    button      252/238
    button_focus 234/205
    selected    212/238
    gauge       240/234
    gauge_fill  205/234
    border      240/234
    shadow      232/232
  )
  ZTUI_THEME_ATTR=(
    window      ""
    title       "bold"
    text        ""
    dim         ""
    button      ""
    button_focus "bold"
    selected    "bold"
    gauge       ""
    gauge_fill  ""
    border      ""
    shadow      ""
  )
  return 0
}
