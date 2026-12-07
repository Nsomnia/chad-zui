# src/ui/layout/viewport_manager.zsh — Terminal viewport size tracking and box placement.
emulate -L zsh
setopt localoptions

# Viewport size in characters. Defaults are the classic 80x24 terminal.
typeset -gi ZTUI_COLS=80 ZTUI_LINES=24
# Set to 1 by the event loop (Agent A) while zcurses is initialised.
# ztui_viewport_refresh reads the real size from stdscr only when this is 1.
typeset -gi ZTUI_CURSES_ACTIVE=0

# ztui_viewport_refresh — refresh ZTUI_COLS / ZTUI_LINES.
# When curses is active, size comes from `zcurses position stdscr`
# (array: cursor y,x, window y,x, size y,x). Otherwise $COLUMNS / $LINES
# are used, falling back to 80x24. No output, status 0.
ztui_viewport_refresh() {
  emulate -L zsh
  setopt localoptions
  local -a pos
  if (( ZTUI_CURSES_ACTIVE )) && zmodload -e zsh/curses; then
    if zcurses position stdscr pos 2>/dev/null; then
      local lines=${pos[5]:-} cols=${pos[6]:-}
      if [[ $lines == <-> ]] && (( lines > 0 )); then
        ZTUI_LINES=$lines
      fi
      if [[ $cols == <-> ]] && (( cols > 0 )); then
        ZTUI_COLS=$cols
      fi
      return 0
    fi
  fi
  if [[ ${COLUMNS:-} == <-> ]] && (( COLUMNS > 0 )); then
    ZTUI_COLS=$COLUMNS
  else
    ZTUI_COLS=80
  fi
  if [[ ${LINES:-} == <-> ]] && (( LINES > 0 )); then
    ZTUI_LINES=$LINES
  else
    ZTUI_LINES=24
  fi
  return 0
}

# ztui_box_center <w> <h> — print "y x" for a w-by-h box centred in the
# viewport. Boxes larger than the viewport are anchored at 0,0.
ztui_box_center() {
  emulate -L zsh
  setopt localoptions
  local w=${1:-0} h=${2:-0} y x
  (( w < 0 )) && w=0
  (( h < 0 )) && h=0
  y=$(( (ZTUI_LINES - h) / 2 ))
  x=$(( (ZTUI_COLS - w) / 2 ))
  (( y < 0 )) && y=0
  (( x < 0 )) && x=0
  print -r -- "$y $x"
}

# ztui_box_clamp <y> <x> <h> <w> — print clamped "y x h w" fully inside
# the viewport. Oversized boxes are shrunk to the viewport; a box that
# would hang off an edge is moved back inside. Minimum size is 1x1.
ztui_box_clamp() {
  emulate -L zsh
  setopt localoptions
  local y=${1:-0} x=${2:-0} h=${3:-1} w=${4:-1}
  (( h < 1 )) && h=1
  (( w < 1 )) && w=1
  (( h > ZTUI_LINES )) && h=$ZTUI_LINES
  (( w > ZTUI_COLS )) && w=$ZTUI_COLS
  (( y < 0 )) && y=0
  (( x < 0 )) && x=0
  (( y + h > ZTUI_LINES )) && y=$(( ZTUI_LINES - h ))
  (( x + w > ZTUI_COLS )) && x=$(( ZTUI_COLS - w ))
  (( y < 0 )) && y=0
  (( x < 0 )) && x=0
  print -r -- "$y $x $h $w"
}
