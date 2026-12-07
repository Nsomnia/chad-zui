# src/ui/widgets/multiselect_widget.zsh — MultiSelectWidget: checklist.
emulate -L zsh
setopt localoptions

# MultiSelectWidget_constructor <id> [key=value ...] [item ...]
# Props: items (newline-separated labels; also accepts positional items),
# selected (string of 0/1 flags, one per item; pre-select with
# selected="101"), min/max (selection constraints, 0 = no bound),
# separator (joiner for the result; the two characters \n mean a newline),
# filter, filtering (0/1: live-filter mode), cursor (position in the
# visible list), offset (first visible row), error. Extends BaseWidget.
# Result: select:<label1><sep><label2>... on Enter when constraints hold.
MultiSelectWidget_constructor() {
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
  local -a arr
  arr=(${(f)items})
  local selected=$(zobj_get $id selected)
  if [[ -z $selected ]]; then
    integer i
    selected=""
    for (( i = 1; i <= ${#arr}; i++ )); do selected+="0"; done
  fi
  zobj_set $id selected "$selected"
  local min=$(zobj_get $id min)
  [[ -z $min ]] && zobj_set $id min 0
  local max=$(zobj_get $id max)
  [[ -z $max ]] && zobj_set $id max 0
  local sep=$(zobj_get $id separator)
  [[ -z $sep ]] && zobj_set $id separator '\n'
  zobj_set $id filter ""
  zobj_set $id filtering 0
  zobj_set $id cursor 0
  zobj_set $id offset 0
  zobj_set $id error ""
  ZOBJ_RESULT=none
  return 0
}

# _ztui_multiselect_visible <id> — fills global array ZTUI_MULTI_VISIBLE
# with the 1-based item indices matching the current filter (all items
# when the filter is empty). Case-insensitive substring match.
typeset -ga ZTUI_MULTI_VISIBLE

_ztui_multiselect_visible() {
  emulate -L zsh
  setopt localoptions
  local id=$1
  local -a items
  items=(${(f)"$(zobj_get $id items)"})
  local filter=$(zobj_get $id filter)
  ZTUI_MULTI_VISIBLE=()
  integer i
  if [[ -z $filter ]]; then
    for (( i = 1; i <= ${#items}; i++ )); do ZTUI_MULTI_VISIBLE+=($i); done
  else
    local lf=${(L)filter}
    for (( i = 1; i <= ${#items}; i++ )); do
      if [[ ${(L)items[$i]} == *$lf* ]]; then ZTUI_MULTI_VISIBLE+=($i); fi
    done
  fi
  return 0
}

# _ztui_multiselect_count <id> — prints the number of selected items.
_ztui_multiselect_count() {
  emulate -L zsh
  setopt localoptions
  local selected=$(zobj_get $1 selected)
  print -r -- ${#${selected//0/}}
  return 0
}

# MultiSelectWidget_selected <id> — prints the selected labels, one per line.
MultiSelectWidget_selected() {
  emulate -L zsh
  setopt localoptions
  local id=$1
  local -a items
  items=(${(f)"$(zobj_get $id items)"})
  local selected=$(zobj_get $id selected)
  integer i
  for (( i = 1; i <= ${#items}; i++ )); do
    [[ ${selected[$i]} == 1 ]] && print -r -- $items[$i]
  done
  return 0
}

MultiSelectWidget_measure() {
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
  h=$(( ${#items} + 5 ))
  (( h > lines_avail - 2 )) && h=$(( lines_avail - 2 ))
  (( h < 6 )) && h=6
  zobj_set $id w $w
  zobj_set $id h $h
  return 0
}

MultiSelectWidget_layout() {
  emulate -L zsh
  setopt localoptions
  BaseWidget_layout $1
  return 0
}

MultiSelectWidget_render() {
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
  local selected=$(zobj_get $id selected)
  _ztui_multiselect_visible $id
  integer row=0 visible_rows=$(( h - 4 )) i idx vpos
  if [[ $(zobj_get $id filtering) == 1 ]]; then
    (( visible_rows-- ))
    ztui_widget_role $win dim
    ztui_widget_text $win $(( y + 1 )) $(( x + 2 )) "/$(zobj_get $id filter)"
    row=1
  fi
  integer first_line=$(( y + 1 + row ))
  (( cursor < offset )) && { offset=$cursor; zobj_set $id offset $offset; }
  (( cursor >= offset + visible_rows )) && { offset=$(( cursor - visible_rows + 1 )); zobj_set $id offset $offset; }
  (( offset < 0 )) && offset=0
  for (( vpos = offset + 1; vpos <= ${#ZTUI_MULTI_VISIBLE} && vpos <= offset + visible_rows; vpos++ )); do
    idx=$ZTUI_MULTI_VISIBLE[$vpos]
    local mark="[ ]"
    [[ ${selected[$idx]} == 1 ]] && mark="[X]"
    if (( vpos - 1 == cursor )); then
      ztui_widget_role $win selected
    else
      ztui_widget_role $win text
    fi
    ztui_widget_text $win $(( first_line + vpos - offset - 1 )) $(( x + 2 )) "$mark ${items[$idx]}"
  done
  ztui_widget_role $win dim
  local footer="Space toggle, Enter confirm, / filter"
  [[ -n $(zobj_get $id error) ]] && footer=$(zobj_get $id error)
  ztui_widget_text $win $(( y + h - 2 )) $(( x + 2 )) "${footer[1,w-4]}"
  ztui_widget_role $win window
  return 0
}

# MultiSelectWidget_handle_key <id> <key>
# up/down (k/j) move; space toggles (honours --max); / enters live-filter
# mode (typing filters, backspace trims, enter/esc leaves it); enter
# confirms when --min holds, else sets error and stays; esc cancels.
MultiSelectWidget_handle_key() {
  emulate -L zsh
  setopt localoptions
  local id=$1 key=$2
  _ztui_multiselect_visible $id
  integer cursor n
  cursor=$(zobj_get $id cursor)
  n=${#ZTUI_MULTI_VISIBLE}
  local selected=$(zobj_get $id selected)
  integer min max count
  min=$(zobj_get $id min)
  max=$(zobj_get $id max)
  if [[ $(zobj_get $id filtering) == 1 ]]; then
    case $key in
      enter|esc)
        zobj_set $id filtering 0
        ZOBJ_RESULT=none
        ;;
      backspace)
        local filter=$(zobj_get $id filter)
        zobj_set $id filter ${filter[1,-2]}
        zobj_set $id cursor 0
        ZOBJ_RESULT=none
        ;;
      *)
        if [[ ${#key} == 1 ]]; then
          zobj_set $id filter "$(zobj_get $id filter)$key"
          zobj_set $id cursor 0
        fi
        ZOBJ_RESULT=none
        ;;
    esac
    return 0
  fi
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
    space|" ")
      if (( n == 0 )); then ZOBJ_RESULT=none; return 0; fi
      integer idx=$ZTUI_MULTI_VISIBLE[$(( cursor + 1 ))]
      if [[ ${selected[$idx]} == 1 ]]; then
        selected=${selected[1,idx-1]}0${selected[idx+1,-1]}
        zobj_set $id selected "$selected"
        zobj_set $id error ""
      else
        count=$(_ztui_multiselect_count $id)
        if [[ $max == <-> ]] && (( max > 0 && count >= max )); then
          zobj_set $id error "Maximum $max selections"
        else
          selected=${selected[1,idx-1]}1${selected[idx+1,-1]}
          zobj_set $id selected "$selected"
          zobj_set $id error ""
        fi
      fi
      ZOBJ_RESULT=none
      ;;
    /)
      zobj_set $id filtering 1
      zobj_set $id filter ""
      zobj_set $id cursor 0
      ZOBJ_RESULT=none
      ;;
    enter)
      count=$(_ztui_multiselect_count $id)
      if [[ $min == <-> ]] && (( min > 0 && count < min )); then
        zobj_set $id error "Select at least $min"
        ZOBJ_RESULT=none
        return 0
      fi
      local sep=$(zobj_get $id separator)
      [[ $sep == "\\n" ]] && sep=$'\n'
      local -a chosen
      chosen=(${(f)"$(MultiSelectWidget_selected $id)"})
      # Join by hand: a variable join string is not expanded inside (j:...:).
      local joined="" first=1 item
      for item in "${chosen[@]}"; do
        if (( first )); then joined=$item; first=0; else joined+="$sep$item"; fi
      done
      ZOBJ_RESULT="select:$joined"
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

MultiSelectWidget_destructor() {
  emulate -L zsh
  setopt localoptions
  return 0
}
