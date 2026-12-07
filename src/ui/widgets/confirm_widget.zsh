# src/ui/widgets/confirm_widget.zsh — ConfirmWidget: Yes/No (+optional Cancel).
emulate -L zsh
setopt localoptions

# ConfirmWidget_constructor <id> [key=value ...] [message lines ...]
# Props: message (text above the buttons), labels (comma-separated, default
# "Yes,No"), include_cancel (0/1: append a Cancel button),
# default_no (0/1: start focus on No instead of Yes), focus.
# Extends BaseWidget. Result: select:yes / select:no / select:cancel.
ConfirmWidget_constructor() {
  emulate -L zsh
  setopt localoptions
  local id=$1
  shift
  BaseWidget_constructor $id "$@"
  local message=$(zobj_get $id message)
  if [[ -z $message && ${#ZTUI_WIDGET_REST} -gt 0 ]]; then
    message=${(F)ZTUI_WIDGET_REST}
  fi
  zobj_set $id message "$message"
  local labels=$(zobj_get $id labels)
  [[ -z $labels ]] && labels="Yes,No"
  if [[ $(zobj_get $id include_cancel) == 1 ]]; then
    labels="$labels,Cancel"
  fi
  zobj_set $id labels "$labels"
  if [[ $(zobj_get $id default_no) == 1 ]]; then
    zobj_set $id focus 1
  else
    zobj_set $id focus 0
  fi
  ZOBJ_RESULT=none
  return 0
}

ConfirmWidget_measure() {
  emulate -L zsh
  setopt localoptions
  local id=$1
  local -a lines labels
  lines=(${(f)"$(zobj_get $id message)"})
  labels=(${(s:,:)$(zobj_get $id labels)})
  integer longest=0 w h
  local line label
  for line in $lines; do (( ${#line} > longest )) && longest=${#line}; done
  for label in $labels; do (( ${#label} + 6 > longest )) && longest=$(( ${#label} + 6 )); done
  integer cols lines_avail
  cols=$(ztui_widget_cols)
  lines_avail=$(ztui_widget_lines)
  w=$(( longest + 6 ))
  (( w < 24 )) && w=24
  (( w > cols - 4 )) && w=$(( cols - 4 ))
  h=$(( ${#lines} + 5 ))
  (( h > lines_avail - 2 )) && h=$(( lines_avail - 2 ))
  (( h < 5 )) && h=5
  zobj_set $id w $w
  zobj_set $id h $h
  return 0
}

ConfirmWidget_layout() {
  emulate -L zsh
  setopt localoptions
  BaseWidget_layout $1
  return 0
}

ConfirmWidget_render() {
  emulate -L zsh
  setopt localoptions
  local id=$1 win=$2
  BaseWidget_render $id $win
  integer x y w h focus
  x=$(zobj_get $id x); y=$(zobj_get $id y)
  w=$(zobj_get $id w); h=$(zobj_get $id h)
  focus=$(zobj_get $id focus)
  local -a lines labels
  lines=(${(f)"$(zobj_get $id message)"})
  labels=(${(s:,:)$(zobj_get $id labels)})
  integer i
  local line
  for (( i = 1; i <= ${#lines}; i++ )); do
    line=$lines[$i]
    ztui_widget_role $win text
    ztui_widget_text $win $(( y + i )) $(( x + (w - ${#line}) / 2 )) "$line"
  done
  integer total=0 bx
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
    ztui_widget_text $win $(( y + h - 2 )) $bx "< $label >"
    ztui_widget_role $win window
    (( bx += ${#label} + 8 ))
  done
  return 0
}

# ConfirmWidget_handle_key <id> <key>
# left/right/up/down/tab cycle focus; enter/space confirm the focused button
# (select:yes / select:no / select:cancel); y/n/c are shortcuts for
# Yes/No/Cancel when that button exists; esc cancels.
ConfirmWidget_handle_key() {
  emulate -L zsh
  setopt localoptions
  local id=$1 key=$2
  local -a labels
  labels=(${(s:,:)$(zobj_get $id labels)})
  integer focus n
  focus=$(zobj_get $id focus)
  n=${#labels}
  local lower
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
      lower=${(L)labels[$(( focus + 1 ))]}
      ZOBJ_RESULT="select:$lower"
      ;;
    y|Y)
      if (( ${labels[(I)Yes]} > 0 )); then ZOBJ_RESULT="select:yes"; else ZOBJ_RESULT=none; fi
      ;;
    n|N)
      if (( ${labels[(I)No]} > 0 )); then ZOBJ_RESULT="select:no"; else ZOBJ_RESULT=none; fi
      ;;
    c|C)
      if (( ${labels[(I)Cancel]} > 0 )); then ZOBJ_RESULT="select:cancel"; else ZOBJ_RESULT=none; fi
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

ConfirmWidget_destructor() {
  emulate -L zsh
  setopt localoptions
  return 0
}
