# tests/unit/test_theme.zsh — Unit tests for src/ui/theme/capability_detector.zsh and theme_engine.zsh.
emulate -L zsh
setopt localoptions

source "${${(%):-%x}:h:h}/test_helpers.zsh"

# NOTE on faking: $terminfo is a READ-ONLY special parameter, so the
# colour count cannot be faked in-process. Detection is therefore
# exercised by varying $TERM (which $terminfo follows: xterm-256color
# reports 256 colours, xterm/linux report 8, dumb/unknown report none)
# and $COLORTERM. Each case saves and restores TERM/COLORTERM.
#
# NOTE on the ZTUI_THEME collision (see _t_th_router_collision below):
# src/cli/router.zsh uses ZTUI_THEME as the SCALAR theme name, while
# src/ui/theme/theme_engine.zsh uses ZTUI_THEME as the ASSOCIATIVE
# array of role->colour pairs. Every ztui_router_parse call does a
# scalar assignment that converts the assoc to a scalar, and the next
# preset application then converts it to a plain indexed array — so in
# the real binary (router_parse always runs before theme apply) every
# theme pair is lost and ztui_theme_get always falls back to
# default/default. The pair assertions in this file therefore fail
# whenever a router_parse has run in this process; that is one root
# cause, not one failure per role/preset.
_t_th_detect() {
  emulate -L zsh
  setopt localoptions
  local st
  local old_term=${TERM:-} old_colorterm=${COLORTERM:-}

  TERM=xterm-256color COLORTERM=
  ztui_theme_detect
  t_eq "256" "$ZTUI_COLOR_MODE" "TERM=xterm-256color, no COLORTERM detects 256"
  t_eq "256" "$ZTUI_COLOR_COUNT" "the colour count is recorded (256)"

  TERM=xterm-256color COLORTERM=truecolor
  ztui_theme_detect
  t_eq "truecolor" "$ZTUI_COLOR_MODE" "COLORTERM=truecolor with 256 colours detects truecolor"

  TERM=xterm-256color COLORTERM=24bit
  ztui_theme_detect
  t_eq "truecolor" "$ZTUI_COLOR_MODE" "COLORTERM=24bit with 256 colours detects truecolor"

  TERM=xterm COLORTERM=truecolor
  ztui_theme_detect
  t_eq "16" "$ZTUI_COLOR_MODE" "COLORTERM=truecolor with only 8 colours falls back to 16 (no truecolor without 256)"

  TERM=xterm COLORTERM=
  ztui_theme_detect
  t_eq "16" "$ZTUI_COLOR_MODE" "TERM=xterm (8 colours) detects 16"
  t_eq "8" "$ZTUI_COLOR_COUNT" "the colour count is recorded (8)"

  TERM=linux COLORTERM=
  ztui_theme_detect
  t_eq "16" "$ZTUI_COLOR_MODE" "TERM=linux with 8 colours detects 16"

  TERM=dumb COLORTERM=
  ztui_theme_detect
  t_eq "mono" "$ZTUI_COLOR_MODE" "TERM=dumb detects mono"
  t_eq "0" "$ZTUI_COLOR_COUNT" "a dumb terminal reports no colours"

  TERM= COLORTERM=
  ztui_theme_detect
  t_eq "mono" "$ZTUI_COLOR_MODE" "an empty TERM detects mono"

  TERM=unknown-term-xyz COLORTERM=
  ztui_theme_detect
  t_eq "mono" "$ZTUI_COLOR_MODE" "an unknown TERM with no colour entry detects mono"

  TERM=xterm-256color COLORTERM=
  ztui_theme_detect
  t_eq "256" "$ZTUI_COLOR_MODE" "detection is repeatable after a mono case"

  TERM=$old_term
  COLORTERM=$old_colorterm
}

_t_th_roles() {
  emulate -L zsh
  setopt localoptions
  local -a roles
  roles=(window title text dim button button_focus selected gauge gauge_fill border shadow)
  local preset role
  for preset in dialog_classic tty_monochrome modern_dark; do
    ztui_theme_apply "$preset" >/dev/null 2>&1
    for role in $roles; do
      if [[ -n ${ZTUI_THEME[$role]:-} ]]; then
        t_ok "preset $preset defines role $role"
      else
        t_fail "preset $preset defines role $role" "ZTUI_THEME[$role] is empty"
      fi
    done
  done
}

_t_th_presets() {
  emulate -L zsh
  setopt localoptions
  local st
  ztui_theme_apply dialog_classic
  st=$?
  t_status 0 $st "applying dialog_classic returns 0"
  t_eq "white/blue" "${ZTUI_THEME[window]}" "dialog_classic window is white on blue"
  t_eq "yellow/blue" "${ZTUI_THEME[title]}" "dialog_classic title is yellow on blue"
  t_eq "black/white" "${ZTUI_THEME[button]}" "dialog_classic button is black on white"
  t_eq "black/cyan" "${ZTUI_THEME[selected]}" "dialog_classic selected is black on cyan"
  t_eq "bold" "${ZTUI_THEME_ATTR[title]}" "dialog_classic titles are bold"

  ztui_theme_apply tty_monochrome
  st=$?
  t_status 0 $st "applying tty_monochrome returns 0"
  t_eq "default/default" "${ZTUI_THEME[window]}" "tty_monochrome window uses default colours"
  t_eq "default/default" "${ZTUI_THEME[title]}" "tty_monochrome title uses default colours"
  t_eq "default/default" "${ZTUI_THEME[selected]}" "tty_monochrome selected uses default colours"
  t_eq "reverse" "${ZTUI_THEME_ATTR[selected]}" "tty_monochrome selected is reverse video"
  t_eq "reverse bold" "${ZTUI_THEME_ATTR[button_focus]}" "tty_monochrome focused button is reverse bold"

  ztui_theme_apply modern_dark
  st=$?
  t_status 0 $st "applying modern_dark returns 0"
  t_eq "252/234" "${ZTUI_THEME[window]}" "modern_dark window is light grey on near-black"
  t_eq "205/234" "${ZTUI_THEME[title]}" "modern_dark title is hot pink (205) on near-black"
  t_eq "234/205" "${ZTUI_THEME[button_focus]}" "modern_dark focused button inverts the accent"
  t_eq "bold" "${ZTUI_THEME_ATTR[title]}" "modern_dark titles are bold"

  ztui_theme_apply dialog_classic
  t_eq "white/blue" "$(ztui_theme_get window)" "theme_get returns the pair for a known role"
  t_eq "white/blue" "$(ztui_theme_get nosuchrole)" "theme_get falls back to the window role for an unknown role"
  t_eq "white/blue" "$(ztui_theme_get)" "theme_get with no role returns the window pair"
}

_t_th_unknown_preset() {
  emulate -L zsh
  setopt localoptions
  local st
  ztui_theme_apply dialog_classic >/dev/null 2>&1
  ztui_theme_apply nosuchpreset >/dev/null 2>&1
  st=$?
  t_status 1 $st "applying an unknown preset returns 1"
  t_eq "default/default" "${ZTUI_THEME[window]}" "an unknown preset falls back to tty_monochrome"
  ztui_theme_apply "" >/dev/null 2>&1
  st=$?
  t_status 0 $st "applying an empty preset name defaults to tty_monochrome and returns 0"
  t_eq "default/default" "${ZTUI_THEME[window]}" "an empty preset name applies tty_monochrome"
}

_t_th_set_without_curses() {
  emulate -L zsh
  setopt localoptions
  local st
  ZTUI_CURSES_ACTIVE=0
  ztui_theme_set ztui_main window 2>/dev/null
  st=$?
  t_status 1 $st "theme_set returns 1 when curses is not active"
}

_t_th_router_collision() {
  emulate -L zsh
  setopt localoptions
  # KNOWN BUG (src/cli/router.zsh vs src/ui/theme/theme_engine.zsh):
  # ZTUI_THEME is both the router's scalar theme NAME and the theme
  # engine's assoc of role->pair. ztui_router_parse does a scalar
  # assignment (ZTUI_THEME=${ZTUI_OPTS[--theme]:-dialog_classic})
  # which converts the assoc to a scalar; the next ztui_theme_apply
  # then converts it to a plain indexed array, so no pair is ever
  # readable again. Reproduction: apply, parse, apply.
  ztui_theme_apply dialog_classic >/dev/null 2>&1
  t_eq "white/blue" "${ZTUI_THEME[window]:-}" "BUG: theme pairs survive a router_parse (pre-parse apply works)"
  ztui_router_parse --theme dialog_classic
  t_eq "association" "${(t)ZTUI_THEME}" "BUG: ZTUI_THEME is still an assoc after router_parse"
  ztui_theme_apply dialog_classic >/dev/null 2>&1
  t_eq "white/blue" "${ZTUI_THEME[window]:-}" "BUG: theme pairs are readable after router_parse + re-apply"
  t_eq "white/blue" "$(ztui_theme_get window)" "BUG: theme_get returns the preset pair after router_parse + re-apply"
}

_t_th_detect
_t_th_roles
_t_th_presets
_t_th_unknown_preset
_t_th_set_without_curses
_t_th_router_collision
