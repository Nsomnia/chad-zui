# src/ui/widgets/button_bar.zsh — ButtonBar: focusable < label > buttons.
emulate -L zsh
setopt localoptions

# ButtonBar_constructor <id> [key=value ...] [label ...]
# Props: buttons (newline-separated labels; also accepts buttons="OK,Cancel"
# or plain positional labels), focus (0-based index of focused button).
# Extends BaseWidget (x/y/w/h/title via ztui_widget_args).
ButtonBar_constructor() {
  emulate -L zsh
  setopt localoptions
  local id=$1
  shift
  BaseWidget_constructor $id "$@"
  local buttons=$(zobj_get $id buttons)
  if [[ -z $buttons && ${#ZTUI_WIDGET_REST} -gt 0 ]]; then
    buttons=${(F)ZTUI_WIDGET_REST}
  elif [[ $buttons == *,* ]]; then
    buttons=${buttons//,/$'\n'}
  fi
  [[ -z $buttons ]] && buttons="OK"
  zobj_set $id buttons "$buttons"
  zobj_set $id focus 0
  ZOBJ_RESULT=none
  return 0
}

# ButtonBar_buttons <id> — prints the button labels, one per line.
ButtonBar_buttons() {
  emulate -L zsh
  setopt localoptions
  local id=$1
  print -r -- "$(zobj_get $id buttons)"
  return 0
}

ButtonBar_measure() {
  emulate -L zsh
  setopt localoptions
  local id=$1
  local -a labels
  labels=(${(f)"$(zobj_get $id buttons)"})
  integer w=2 n
  local label
  for label in $labels; do
    (( w += ${#label} + 6 ))
  done
  n=${#labels}
  (( n > 1 )) && (( w += (n - 1) * 2 ))
  local cols=$(ztui_widget_cols)
  (( w > cols - 4 )) && w=$(( cols - 4 ))
  (( w < 10 )) && w=10
  zobj_set $id w $w
  zobj_set $id h 3
  return 0
}

ButtonBar_layout() {
  emulate -L zsh
  setopt localoptions
  BaseWidget_layout $1
  return 0
}

# ButtonBar_render <id> <win> — buttons centred on row y+1, focused button
# drawn with the button_focus role, the rest with the button role.
ButtonBar_render() {
  emulate -L zsh
  setopt localoptions
  local id=$1 win=$2
  integer x y w h focus
  x=$(zobj_get $id x); y=$(zobj_get $id y)
  w=$(zobj_get $id w); h=$(zobj_get $id h)
  focus=$(zobj_get $id focus)
  local -a labels
  labels=(${(f)"$(zobj_get $id buttons)"})
  integer total=0 i bx
  local label
  for label in $labels; do (( total += ${#label} + 6 )); done
  (( ${#labels} > 1 )) && (( total += (${#labels} - 1) * 2 ))
  bx=$(( x + (w - total) / 2 ))
  (( bx < x + 1 )) && bx=$(( x + 1 ))
  for (( i = 1; i <= ${#labels}; i++ )); do
    label=$labels[$i]
    if (( i - 1 == focus )); then
      ztui_widget_role $win button_focus
    else
      ztui_widget_role $win button
    fi
    ztui_widget_text $win $(( y + 1 )) $bx "< $label >"
    ztui_widget_role $win window
    (( bx += ${#label} + 8 ))
  done
  return 0
}

# ButtonBar_handle_key <id> <key>
# left/h/up: previous button (wraps); right/l/tab/down: next button (wraps);
# enter/space: ZOBJ_RESULT=select:<label>; esc: cancel.
ButtonBar_handle_key() {
  emulate -L zsh
  setopt localoptions
  local id=$1 key=$2
  local -a labels
  labels=(${(f)"$(zobj_get $id buttons)"})
  integer focus n
  focus=$(zobj_get $id focus)
  n=${#labels}
  (( n == 0 )) && { ZOBJ_RESULT=none; return 0; }
  case $key in
    left|h|up)
      focus=$(( (focus - 1 + n) % n ))
      zobj_set $id focus $focus
      ZOBJ_RESULT=none
      ;;
    right|l|tab|down)
      focus=$(( (focus + 1) % n ))
      zobj_set $id focus $focus
      ZOBJ_RESULT=none
      ;;
    enter|space|" ")
      ZOBJ_RESULT="select:${labels[$(( focus + 1 ))]}"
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

ButtonBar_destructor() {
  emulate -L zsh
  setopt localoptions
  return 0
}
