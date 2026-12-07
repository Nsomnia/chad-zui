# src/ui/theme/presets/tty_monochrome.zsh — High-contrast TTY-safe monochrome theme.
emulate -L zsh
setopt localoptions

# tty_monochrome_theme — populate ZTUI_THEME / ZTUI_THEME_ATTR using only
# default/default colours, so it renders on any terminal including a bare
# Linux console or dumb terminal. Emphasis comes from bold / reverse /
# dim attributes alone, never from colour.
tty_monochrome_theme() {
  emulate -L zsh
  setopt localoptions
  ZTUI_THEME=(
    window      default/default
    title       default/default
    text        default/default
    dim         default/default
    button      default/default
    button_focus default/default
    selected    default/default
    gauge       default/default
    gauge_fill  default/default
    border      default/default
    shadow      default/default
  )
  ZTUI_THEME_ATTR=(
    window      ""
    title       "bold"
    text        ""
    dim         "dim"
    button      ""
    button_focus "reverse bold"
    selected    "reverse"
    gauge       ""
    gauge_fill  "reverse"
    border      ""
    shadow      "dim"
  )
  return 0
}
