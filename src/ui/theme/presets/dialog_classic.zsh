# src/ui/theme/presets/dialog_classic.zsh — Authentic dialog blue/gray/cyan look.
emulate -L zsh
setopt localoptions

# dialog_classic_theme — populate ZTUI_THEME / ZTUI_THEME_ATTR with the
# classic dialog palette: white text on a blue field, yellow titles,
# cyan accents, black-on-white buttons, black shadow.
dialog_classic_theme() {
  emulate -L zsh
  setopt localoptions
  ZTUI_THEME=(
    window      white/blue
    title       yellow/blue
    text        white/blue
    dim         cyan/blue
    button      black/white
    button_focus blue/white
    selected    black/cyan
    gauge       white/blue
    gauge_fill  yellow/blue
    border      white/blue
    shadow      black/black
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
    gauge_fill  "bold"
    border      ""
    shadow      ""
  )
  return 0
}
