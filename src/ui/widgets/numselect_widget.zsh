# src/ui/widgets/numselect_widget.zsh — NumSelectWidget: numerical spinbox.
emulate -L zsh
setopt localoptions

# NumSelectWidget_constructor <id> [key=value ...]
# Props: min (default 0), max (default 100), step (default 1),
# large_step (default step*10), value (default 50), typed (direct-typing
# buffer, committed on Enter). Extends BaseWidget.
# Result: select:<value> on Enter, cancel on ESC.
NumSelectWidget_constructor() {
  emulate -L zsh
  setopt localoptions
  local id=$1
  shift
  BaseWidget_constructor $id "$@"
  local min=$(zobj_get $id min)
  [[ -z $min ]] && zobj_set $id min 0
  local max=$(zobj_get $id max)
  [[ -z $max ]] && zobj_set $id max 100
  local step=$(zobj_get $id step)
  [[ -z $step ]] && zobj_set $id step 1
  local value=$(zobj_get $id value)
  [[ -z $value ]] && zobj_set $id value 50
  local large=$(zobj_get $id large_step)
  if [[ -z $large ]]; then
    step=$(zobj_get $id step)
    zobj_set $id large_step $(( step * 10 ))
  fi
  zobj_set $id typed ""
  # Clamp the initial value into range.
  NumSelectWidget_clamp $id
  ZOBJ_RESULT=none
  return 0
}

# NumSelectWidget_clamp <id> — clamps value into [min, max].
NumSelectWidget_clamp() {
  emulate -L zsh
  setopt localoptions
  local id=$1
  integer value min max
  value=$(zobj_get $id value)
  min=$(zobj_get $id min)
  max=$(zobj_get $id max)
  (( value < min )) && value=$min
  (( value > max )) && value=$max
  zobj_set $id value $value
  return 0
}

# _ztui_numselect_add <id> <delta> — adds delta to value and clamps.
_ztui_numselect_add() {
  emulate -L zsh
  setopt localoptions
  local id=$1 delta=$2
  integer value
  value=$(zobj_get $id value)
  zobj_set $id value $(( value + delta ))
  NumSelectWidget_clamp $id
  return 0
}

NumSelectWidget_measure() {
  emulate -L zsh
  setopt localoptions
  local id=$1
  zobj_set $id w 40
  zobj_set $id h 7
  return 0
}

NumSelectWidget_layout() {
  emulate -L zsh
  setopt localoptions
  BaseWidget_layout $1
  return 0
}

NumSelectWidget_render() {
  emulate -L zsh
  setopt localoptions
  local id=$1 win=$2
  BaseWidget_render $id $win
  integer x y w h
  x=$(zobj_get $id x); y=$(zobj_get $id y)
  w=$(zobj_get $id w); h=$(zobj_get $id h)
  local value=$(zobj_get $id value)
  local typed=$(zobj_get $id typed)
  local shown=$value
  [[ -n $typed ]] && shown=$typed
  ztui_widget_role $win title
  ztui_widget_text $win $(( y + 2 )) $(( x + (w - ${#shown} - 4) / 2 )) "< $shown >"
  ztui_widget_role $win dim
  ztui_widget_text $win $(( y + 4 )) $(( x + 2 )) "Min $(zobj_get $id min)  Max $(zobj_get $id max)  Step $(zobj_get $id step)"
  ztui_widget_role $win text
  ztui_widget_text $win $(( y + 5 )) $(( x + 2 )) "Up/Down +/- step, PgUp/PgDn x10, type a number"
  ztui_widget_role $win window
  return 0
}

# NumSelectWidget_handle_key <id> <key>
# up/+: +step; down/-: -step; pgup: +large_step; pgdn: -large_step;
# digits (and a leading - when min < 0) build the typed buffer;
# backspace trims it; enter commits the typed value (clamped) and returns
# select:<value>; esc cancels.
NumSelectWidget_handle_key() {
  emulate -L zsh
  setopt localoptions
  local id=$1 key=$2
  integer step large
  step=$(zobj_get $id step)
  large=$(zobj_get $id large_step)
  case $key in
    up|+)    _ztui_numselect_add $id $step; ZOBJ_RESULT=none ;;
    down|-)  _ztui_numselect_add $id $((-step)); ZOBJ_RESULT=none ;;
    pgup)    _ztui_numselect_add $id $large; ZOBJ_RESULT=none ;;
    pgdn)    _ztui_numselect_add $id $((-large)); ZOBJ_RESULT=none ;;
    backspace)
      local typed=$(zobj_get $id typed)
      zobj_set $id typed ${typed[1,-2]}
      ZOBJ_RESULT=none
      ;;
    enter)
      local typed=$(zobj_get $id typed)
      if [[ -n $typed && $typed =~ ^-?[0-9]+$ ]]; then
        zobj_set $id value $typed
        NumSelectWidget_clamp $id
        zobj_set $id typed ""
      fi
      ZOBJ_RESULT="select:$(zobj_get $id value)"
      ;;
    esc)
      ZOBJ_RESULT=cancel
      ;;
    *)
      if [[ $key == [0-9] ]]; then
        zobj_set $id typed "$(zobj_get $id typed)$key"
        ZOBJ_RESULT=none
      elif [[ $key == "-" ]]; then
        integer min
        min=$(zobj_get $id min)
        local typed=$(zobj_get $id typed)
        if (( min < 0 )) && [[ -z $typed ]]; then
          zobj_set $id typed "-"
        fi
        ZOBJ_RESULT=none
      else
        ZOBJ_RESULT=none
      fi
      ;;
  esac
  return 0
}

NumSelectWidget_destructor() {
  emulate -L zsh
  setopt localoptions
  return 0
}
