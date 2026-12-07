# src/ui/layout/box_model.zsh — Padding, margins, borders, shadows and centring math.
emulate -L zsh
setopt localoptions

# All helpers take a box as <y> <x> <h> <w> (0-based, sizes in characters)
# and print a new box in the same "y x h w" form. Pure arithmetic only.

# ztui_box_inner <y> <x> <h> <w> [border] — box inside the border.
# border defaults to 1. Sizes are floored at 0.
ztui_box_inner() {
  emulate -L zsh
  setopt localoptions
  local y=${1:-0} x=${2:-0} h=${3:-0} w=${4:-0} b=${5:-1}
  (( b < 0 )) && b=0
  y=$(( y + b ))
  x=$(( x + b ))
  h=$(( h - 2 * b ))
  w=$(( w - 2 * b ))
  (( h < 0 )) && h=0
  (( w < 0 )) && w=0
  print -r -- "$y $x $h $w"
}

# ztui_box_pad <y> <x> <h> <w> [pad] — box after applying uniform padding
# on all four sides. pad defaults to 1.
ztui_box_pad() {
  emulate -L zsh
  setopt localoptions
  local y=${1:-0} x=${2:-0} h=${3:-0} w=${4:-0} p=${5:-1}
  (( p < 0 )) && p=0
  y=$(( y + p ))
  x=$(( x + p ))
  h=$(( h - 2 * p ))
  w=$(( w - 2 * p ))
  (( h < 0 )) && h=0
  (( w < 0 )) && w=0
  print -r -- "$y $x $h $w"
}

# ztui_box_margin <y> <x> <h> <w> [margin] — box after reserving a uniform
# margin around it (content area shrinks by margin on every side).
# margin defaults to 1.
ztui_box_margin() {
  emulate -L zsh
  setopt localoptions
  local y=${1:-0} x=${2:-0} h=${3:-0} w=${4:-0} m=${5:-1}
  (( m < 0 )) && m=0
  y=$(( y + m ))
  x=$(( x + m ))
  h=$(( h - 2 * m ))
  w=$(( w - 2 * m ))
  (( h < 0 )) && h=0
  (( w < 0 )) && w=0
  print -r -- "$y $x $h $w"
}

# ztui_box_content <y> <x> <h> <w> [border] [pad] — content area after
# both a border and inner padding are removed. Defaults: border 1, pad 0.
ztui_box_content() {
  emulate -L zsh
  setopt localoptions
  local y=${1:-0} x=${2:-0} h=${3:-0} w=${4:-0} b=${5:-1} p=${6:-0}
  (( b < 0 )) && b=0
  (( p < 0 )) && p=0
  local inset=$(( b + p ))
  y=$(( y + inset ))
  x=$(( x + inset ))
  h=$(( h - 2 * inset ))
  w=$(( w - 2 * inset ))
  (( h < 0 )) && h=0
  (( w < 0 )) && w=0
  print -r -- "$y $x $h $w"
}

# ztui_box_shadow <y> <x> <h> <w> — the shadow of a box, offset one row
# down and two columns right (the classic dialog shadow), same size.
# The shadow is not clamped here; callers clamp it with ztui_box_clamp.
ztui_box_shadow() {
  emulate -L zsh
  setopt localoptions
  local y=${1:-0} x=${2:-0} h=${3:-0} w=${4:-0}
  print -r -- "$(( y + 1 )) $(( x + 2 )) $h $w"
}

# ztui_box_fit <h> <w> [max_h] [max_w] — shrink a box to fit inside the
# given maxima (defaults: the viewport, read from ZTUI_LINES / ZTUI_COLS
# set by ztui_viewport_refresh). Prints "h w". Minimum size is 1x1.
ztui_box_fit() {
  emulate -L zsh
  setopt localoptions
  local h=${1:-1} w=${2:-1} max_h=${3:-$ZTUI_LINES} max_w=${4:-$ZTUI_COLS}
  (( h < 1 )) && h=1
  (( w < 1 )) && w=1
  (( h > max_h )) && h=$max_h
  (( w > max_w )) && w=$max_w
  print -r -- "$h $w"
}
