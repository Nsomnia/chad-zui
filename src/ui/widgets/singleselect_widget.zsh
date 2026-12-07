# src/ui/widgets/singleselect_widget.zsh — SingleSelectWidget: radio list.
emulate -L zsh
setopt localoptions

# SingleSelectWidget_constructor <id> [key=value ...] [item ...]
# Props: items (newline-separated labels; also accepts positional items),
# cursor (0-based index of the focused item), offset (first visible row).
# Extends BaseWidget. Result: select:<label> on Enter, cancel on ESC.
SingleSelectWidget_constructor() {
  emulate -L zsh
  setopt localoptions
  local id=$1
  shift
  BaseWidget_constructor $id "$@"
  local items=$(zobj_get $id items)
  if [[ -z $items && ${#ZTUI_WIDGET_REST} -gt 0 ]]; then
    items=${(F)ZTUI_WIDGET_REST}
  fi
  zobj_set $id items "$items"
  zobj_set $id cursor 0
  zobj_set $id offset 0
  ZOBJ_RESULT=none
  return 0
}

SingleSelectWidget_measure() {
  emulate -L zsh
  setopt localoptions
  local id=$1
  local -a items
  items=(${(f)"$(zobj_get $id items)"})
  integer longest=0 w h
  local item
  for item in $items; do (( ${#item} + 4 > longest )) && longest=$(( ${#item} + 4 )); done
  integer cols lines_avail
  cols=$(ztui_widget_cols)
  lines_avail=$(ztui_widget_lines)
  w=$(( longest + 4 ))
  (( w < 24 )) && w=24
  (( w > cols - 4 )) && w=$(( cols - 4 ))
  h=$(( ${#items} + 4 ))
  (( h > lines_avail - 2 )) && h=$(( lines_avail - 2 ))
  (( h < 5 )) && h=5
  zobj_set $id w $w
  zobj_set $id h $h
  return 0
}

SingleSelectWidget_layout() {
  emulate -L zsh
  setopt localoptions
  BaseWidget_layout $1
  return 0
}

SingleSelectWidget_render() {
  emulate -L zsh
  setopt localoptions
  local id=$1 win=$2
  BaseWidget_render $id $win
  integer x y w h cursor offset
  x=$(zobj_get $id x); y=$(zobj_get $id y)
  w=$(zobj_get $id w); h=$(zobj_get $id h)
  cursor=$(zobj_get $id cursor)
  offset=$(zobj_get $id offset)
  local -a items
  items=(${(f)"$(zobj_get $id items)"})
  integer visible_rows=$(( h - 3 )) i idx
  (( visible_rows < 1 )) && visible_rows=1
  (( cursor < offset )) && { offset=$cursor; zobj_set $id offset $offset; }
  (( cursor >= offset + visible_rows )) && { offset=$(( cursor - visible_rows + 1 )); zobj_set $id offset $offset; }
  (( offset < 0 )) && offset=0
  for (( i = offset + 1; i <= ${#items} && i <= offset + visible_rows; i++ )); do
    local mark="( )"
    (( i - 1 == cursor )) && mark="(o)"
    if (( i - 1 == cursor )); then
      ztui_widget_role $win selected
    else
      ztui_widget_role $win text
    fi
    ztui_widget_text $win $(( y + i - offset )) $(( x + 2 )) "$mark ${items[$i]}"
  done
  ztui_widget_role $win window
  return 0
}

# SingleSelectWidget_handle_key <id> <key>
# up/down (k/j) move, home/end jump, enter/space select the focused item
# (select:<label>), esc cancels.
SingleSelectWidget_handle_key() {
  emulate -L zsh
  setopt localoptions
  local id=$1 key=$2
  local -a items
  items=(${(f)"$(zobj_get $id items)"})
  integer cursor n
  cursor=$(zobj_get $id cursor)
  n=${#items}
  case $key in
    up|k)
      (( n > 0 && cursor > 0 )) && (( cursor-- ))
      zobj_set $id cursor $cursor
      ZOBJ_RESULT=none
      ;;
    down|j)
      (( n > 0 && cursor < n - 1 )) && (( cursor++ ))
      zobj_set $id cursor $cursor
      ZOBJ_RESULT=none
      ;;
    home) zobj_set $id cursor 0; ZOBJ_RESULT=none ;;
    end)  (( n > 0 )) && zobj_set $id cursor $(( n - 1 )); ZOBJ_RESULT=none ;;
    enter|space|" ")
      if (( n > 0 )); then
        ZOBJ_RESULT="select:${items[$(( cursor + 1 ))]}"
      else
        ZOBJ_RESULT=none
      fi
      ;;
    esc)
      ZOBJ_RESULT=cancel
      ;;
    *)
      ZOBJ_RESULT=none
      ;;
  esac
  return 0
}

SingleSelectWidget_destructor() {
  emulate -L zsh
  setopt localoptions
  return 0
}
