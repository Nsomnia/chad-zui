# src/ui/widgets/msgbox_widget.zsh — MsgBoxWidget: scrollable text viewer.
emulate -L zsh
setopt localoptions

# MsgBoxWidget_constructor <id> [key=value ...] [text lines ...]
# Props: text (newline-separated), scroll (0/1: enable scrolling; when 0 any
# key dismisses), timeout (seconds, 0 = wait forever), buttons (label,
# default "OK"), offset (first visible line), started (epoch seconds at
# construction, for the timeout). Extends BaseWidget.
MsgBoxWidget_constructor() {
  emulate -L zsh
  setopt localoptions
  local id=$1
  shift
  BaseWidget_constructor $id "$@"
  local text=$(zobj_get $id text)
  if [[ -z $text && ${#ZTUI_WIDGET_REST} -gt 0 ]]; then
    text=${(F)ZTUI_WIDGET_REST}
  fi
  zobj_set $id text "$text"
  local scroll=$(zobj_get $id scroll)
  [[ -z $scroll ]] && zobj_set $id scroll 0
  local timeout=$(zobj_get $id timeout)
  [[ -z $timeout ]] && zobj_set $id timeout 0
  local buttons=$(zobj_get $id buttons)
  [[ -z $buttons ]] && zobj_set $id buttons "OK"
  zobj_set $id offset 0
  if (( ${+EPOCHSECONDS} )); then
    zobj_set $id started $EPOCHSECONDS
  else
    zobj_set $id started $SECONDS
  fi
  ZOBJ_RESULT=none
  return 0
}

MsgBoxWidget_measure() {
  emulate -L zsh
  setopt localoptions
  local id=$1
  local -a lines
  ztui_widget_split_lines "$(zobj_get $id text)"
  lines=("${ZTUI_WIDGET_SPLIT[@]}")
  integer longest=0 w h
  local line
  for line in $lines; do (( ${#line} > longest )) && longest=${#line}; done
  integer cols lines_avail
  cols=$(ztui_widget_cols)
  lines_avail=$(ztui_widget_lines)
  w=$(( longest + 4 ))
  (( w < 20 )) && w=20
  (( w > cols - 4 )) && w=$(( cols - 4 ))
  h=$(( ${#lines} + 4 ))
  (( h > lines_avail - 2 )) && h=$(( lines_avail - 2 ))
  (( h < 5 )) && h=5
  zobj_set $id w $w
  zobj_set $id h $h
  return 0
}

MsgBoxWidget_layout() {
  emulate -L zsh
  setopt localoptions
  BaseWidget_layout $1
  return 0
}

# MsgBoxWidget_render <id> <win> — border+title, visible text lines, a
# scrollbar glyph on the right edge when scrolling, OK button on the last row.
MsgBoxWidget_render() {
  emulate -L zsh
  setopt localoptions
  local id=$1 win=$2
  BaseWidget_render $id $win
  integer x y w h offset
  x=$(zobj_get $id x); y=$(zobj_get $id y)
  w=$(zobj_get $id w); h=$(zobj_get $id h)
  offset=$(zobj_get $id offset)
  local -a lines
  ztui_widget_split_lines "$(zobj_get $id text)"
  lines=("${ZTUI_WIDGET_SPLIT[@]}")
  integer visible=$(( h - 4 )) i idx
  (( visible < 1 )) && visible=1
  local line
  for (( i = 0; i < visible; i++ )); do
    idx=$(( offset + i + 1 ))
    (( idx > ${#lines} )) && break
    line=$lines[$idx]
    ztui_widget_role $win text
    ztui_widget_text $win $(( y + 1 + i )) $(( x + 2 )) "${line[1,w-4]}"
  done
  if [[ $(zobj_get $id scroll) == 1 ]] && (( ${#lines} > visible )); then
    integer spos slen
    if (( ${+functions[ztui_scrollbar]} )); then
      local -a sb
      sb=(${(ps: :)$(ztui_scrollbar ${#lines} $visible $offset $visible)})
      spos=$sb[1]; slen=$sb[2]
    else
      spos=$(( offset * visible / ${#lines} ))
      slen=$(( visible * visible / ${#lines} ))
      (( slen < 1 )) && slen=1
    fi
    ztui_widget_role $win dim
    for (( i = 0; i < slen; i++ )); do
      ztui_widget_text $win $(( y + 1 + spos + i )) $(( x + w - 2 )) "│"
    done
  fi
  local -a blabels
  blabels=(${(f)"$(zobj_get $id buttons)"})
  local label=${blabels[1]:-OK}
  ztui_widget_role $win button
  ztui_widget_text $win $(( y + h - 2 )) $(( x + (w - ${#label} - 4) / 2 )) "< $label >"
  ztui_widget_role $win window
  return 0
}

# MsgBoxWidget_tick <id> — call from the event loop when polling: if the
# timeout has elapsed, sets ZOBJ_RESULT=ok and returns 0, else returns 1.
MsgBoxWidget_tick() {
  emulate -L zsh
  setopt localoptions
  local id=$1
  integer timeout started now
  timeout=$(zobj_get $id timeout)
  (( timeout > 0 )) || return 1
  started=$(zobj_get $id started)
  if (( ${+EPOCHSECONDS} )); then now=$EPOCHSECONDS; else now=$SECONDS; fi
  if (( now - started >= timeout )); then
    ZOBJ_RESULT=ok
    return 0
  fi
  return 1
}

# MsgBoxWidget_handle_key <id> <key>
# up/k pgup home / down/j pgdn end scroll when scroll=1; enter/space dismiss
# with ok; esc cancels. When scroll=0 any key dismisses with ok.
MsgBoxWidget_handle_key() {
  emulate -L zsh
  setopt localoptions
  local id=$1 key=$2
  integer h offset total visible maxoff
  h=$(zobj_get $id h)
  offset=$(zobj_get $id offset)
  local -a lines
  ztui_widget_split_lines "$(zobj_get $id text)"
  lines=("${ZTUI_WIDGET_SPLIT[@]}")
  total=${#lines}
  visible=$(( h - 4 ))
  (( visible < 1 )) && visible=1
  maxoff=$(( total - visible ))
  (( maxoff < 0 )) && maxoff=0
  local scroll=$(zobj_get $id scroll)
  case $key in
    up|k)
      (( offset > 0 )) && (( offset-- ))
      zobj_set $id offset $offset
      ZOBJ_RESULT=none
      ;;
    down|j)
      (( offset < maxoff )) && (( offset++ ))
      zobj_set $id offset $offset
      ZOBJ_RESULT=none
      ;;
    pgup)
      (( offset -= visible ))
      (( offset < 0 )) && offset=0
      zobj_set $id offset $offset
      ZOBJ_RESULT=none
      ;;
    pgdn)
      (( offset += visible ))
      (( offset > maxoff )) && offset=$maxoff
      zobj_set $id offset $offset
      ZOBJ_RESULT=none
      ;;
    home)
      zobj_set $id offset 0
      ZOBJ_RESULT=none
      ;;
    end)
      zobj_set $id offset $maxoff
      ZOBJ_RESULT=none
      ;;
    enter|space|" ")
      ZOBJ_RESULT=ok
      ;;
    esc)
      ZOBJ_RESULT=cancel
      ;;
    *)
      if [[ $scroll == 1 ]]; then
        ZOBJ_RESULT=none
      else
        ZOBJ_RESULT=ok
      fi
      ;;
  esac
  return 0
}

MsgBoxWidget_destructor() {
  emulate -L zsh
  setopt localoptions
  return 0
}
