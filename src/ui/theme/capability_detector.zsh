# src/ui/theme/capability_detector.zsh — Detect terminal colour capability.
emulate -L zsh
setopt localoptions

# Result of ztui_theme_detect: truecolor | 256 | 16 | mono.
typeset -g ZTUI_COLOR_MODE=""
# Raw colour count reported by terminfo (0 when unknown).
typeset -gi ZTUI_COLOR_COUNT=0

# ztui_theme_detect — set ZTUI_COLOR_MODE from $terminfo[colors],
# $COLORTERM and $TERM.
#   truecolor — COLORTERM is truecolor/24bit and terminfo reports >= 256
#   256       — terminfo reports >= 256 colours, or TERM names 256color
#   16        — terminfo reports 8..255 colours
#   mono      — fewer than 8 colours, TERM is dumb/empty, or a colourless
#               linux console
# No output, status 0.
ztui_theme_detect() {
  emulate -L zsh
  setopt localoptions
  local colors=0 term=${TERM:-}
  if ! (( ${+terminfo} )); then
    zmodload zsh/terminfo 2>/dev/null
  fi
  if (( ${+terminfo} )); then
    if [[ ${terminfo[colors]:-} == <-> ]]; then
      colors=${terminfo[colors]}
    fi
  fi
  (( colors < 0 )) && colors=0
  ZTUI_COLOR_COUNT=$colors
  case $term in
    ''|dumb) ZTUI_COLOR_MODE=mono; return 0 ;;
    linux)   if (( colors >= 8 )); then ZTUI_COLOR_MODE=16; else ZTUI_COLOR_MODE=mono; fi; return 0 ;;
  esac
  case ${COLORTERM:-} in
    truecolor|24bit)
      if (( colors >= 256 )); then ZTUI_COLOR_MODE=truecolor; return 0; fi
      ;;
  esac
  if (( colors >= 256 )); then
    ZTUI_COLOR_MODE=256
  elif [[ $term == *256color* ]]; then
    ZTUI_COLOR_MODE=256
  elif (( colors >= 8 )); then
    ZTUI_COLOR_MODE=16
  else
    ZTUI_COLOR_MODE=mono
  fi
  return 0
}
