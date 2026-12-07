# src/ui/layout/scrollable_region.zsh — Scroll offset clamping and scrollbar geometry.
emulate -L zsh
setopt localoptions

# ztui_scroll_clamp <offset> <total> <visible> — print the offset clamped
# to the valid range 0 .. max(total - visible, 0). When everything fits,
# the offset is always 0.
ztui_scroll_clamp() {
  emulate -L zsh
  setopt localoptions
  local offset=${1:-0} total=${2:-0} visible=${3:-1} maxoff
  (( visible < 1 )) && visible=1
  (( total < 0 )) && total=0
  maxoff=$(( total - visible ))
  (( maxoff < 0 )) && maxoff=0
  (( offset < 0 )) && offset=0
  (( offset > maxoff )) && offset=$maxoff
  print -r -- "$offset"
}

# ztui_scrollbar <total> <visible> <offset> <height> — print "pos len"
# for a scrollbar thumb of the given track height. When everything fits
# the thumb fills the track (pos 0, len height). The thumb is at least
# 1 row tall and never runs past the end of the track.
ztui_scrollbar() {
  emulate -L zsh
  setopt localoptions
  local total=${1:-0} visible=${2:-1} offset=${3:-0} height=${4:-1} len pos
  (( visible < 1 )) && visible=1
  (( height < 1 )) && height=1
  (( total < 0 )) && total=0
  if (( total <= visible )); then
    print -r -- "0 $height"
    return 0
  fi
  offset=$(ztui_scroll_clamp "$offset" "$total" "$visible")
  len=$(( height * visible / total ))
  (( len < 1 )) && len=1
  (( len > height )) && len=$height
  if (( height > len )); then
    pos=$(( offset * (height - len) / (total - visible) ))
  else
    pos=0
  fi
  (( pos < 0 )) && pos=0
  (( pos + len > height )) && pos=$(( height - len ))
  print -r -- "$pos $len"
}

# ztui_scroll_ensure_visible <offset> <selected> <visible> — print the
# smallest offset adjustment that brings item <selected> (0-based) into
# a <visible>-row viewport, keeping the current offset when possible.
ztui_scroll_ensure_visible() {
  emulate -L zsh
  setopt localoptions
  local offset=${1:-0} selected=${2:-0} visible=${3:-1} total=${4:-0}
  (( visible < 1 )) && visible=1
  (( selected < 0 )) && selected=0
  if (( total > 0 )) && (( selected >= total )); then
    selected=$(( total - 1 ))
  fi
  (( offset < 0 )) && offset=0
  if (( selected < offset )); then
    offset=$selected
  elif (( selected >= offset + visible )); then
    offset=$(( selected - visible + 1 ))
  fi
  if (( total > 0 )); then
    offset=$(ztui_scroll_clamp "$offset" "$total" "$visible")
  fi
  print -r -- "$offset"
}
