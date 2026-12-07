# src/ui/widgets/form_widget.zsh — FormWidget: composite input/toggle/num fields.
emulate -L zsh
setopt localoptions

# FormWidget_constructor <id> [key=value ...] [field-spec ...]
# Fields are newline-separated lines in prop `fields` (or positional specs)
# of the form:
#   key|type|label|value|opts|min|max|step
# type is input (free text), toggle (value 0/1), or numselect (integer
# value clamped to min/max, adjusted by step). opts is reserved for future
# use (e.g. option lists). Field values must not contain '|'.
# Props: focus (0-based focused field), result (key=value lines after Enter).
# Extends BaseWidget. Result: ok on Enter (result in prop `result`),
# cancel on ESC.
FormWidget_constructor() {
  emulate -L zsh
  setopt localoptions
  local id=$1
  shift
  BaseWidget_constructor $id "$@"
  local fields=$(zobj_get $id fields)
  if [[ -z $fields && ${#ZTUI_WIDGET_REST} -gt 0 ]]; then
    fields=${(F)ZTUI_WIDGET_REST}
  fi
  zobj_set $id fields "$fields"
  zobj_set $id focus 0
  zobj_set $id result ""
  ZOBJ_RESULT=none
  return 0
}

# _ztui_form_fields <id> — fills global array ZTUI_FORM_FIELDS with the
# raw field lines.
typeset -ga ZTUI_FORM_FIELDS

_ztui_form_fields() {
  emulate -L zsh
  setopt localoptions
  ZTUI_FORM_FIELDS=(${(f)"$(zobj_get $1 fields)"})
  return 0
}

# _ztui_form_set_field <id> <idx> <line> — replaces field line idx (1-based).
_ztui_form_set_field() {
  emulate -L zsh
  setopt localoptions
  local id=$1 idx=$2 line=$3
  _ztui_form_fields $id
  ZTUI_FORM_FIELDS[$idx]=$line
  zobj_set $id fields "${(F)ZTUI_FORM_FIELDS}"
  return 0
}

# FormWidget_values <id> — prints the field values as key=value lines.
FormWidget_values() {
  emulate -L zsh
  setopt localoptions
  local id=$1
  _ztui_form_fields $id
  local -a parts
  local line
  for line in $ZTUI_FORM_FIELDS; do
    ztui_widget_split_bar "$line"
    parts=("${ZTUI_WIDGET_SPLIT[@]}")
    print -r -- "${parts[1]}=${parts[4]}"
  done
  return 0
}

# FormWidget_field <id> <key> — prints the raw field line for key, if any.
FormWidget_field() {
  emulate -L zsh
  setopt localoptions
  local id=$1 key=$2
  _ztui_form_fields $id
  local -a parts
  local line
  for line in $ZTUI_FORM_FIELDS; do
    ztui_widget_split_bar "$line"
    parts=("${ZTUI_WIDGET_SPLIT[@]}")
    if [[ $parts[1] == $key ]]; then
      print -r -- "$line"
      return 0
    fi
  done
  return 1
}

FormWidget_measure() {
  emulate -L zsh
  setopt localoptions
  local id=$1
  _ztui_form_fields $id
  integer longest=0 w h
  local -a parts
  local line
  for line in $ZTUI_FORM_FIELDS; do
    ztui_widget_split_bar "$line"
    parts=("${ZTUI_WIDGET_SPLIT[@]}")
    integer len=$(( ${#parts[3]} + ${#parts[4]} + 8 ))
    (( len > longest )) && longest=$len
  done
  integer cols lines_avail
  cols=$(ztui_widget_cols)
  lines_avail=$(ztui_widget_lines)
  w=$(( longest + 4 ))
  (( w < 30 )) && w=30
  (( w > cols - 4 )) && w=$(( cols - 4 ))
  h=$(( ${#ZTUI_FORM_FIELDS} + 4 ))
  (( h > lines_avail - 2 )) && h=$(( lines_avail - 2 ))
  (( h < 5 )) && h=5
  zobj_set $id w $w
  zobj_set $id h $h
  return 0
}

FormWidget_layout() {
  emulate -L zsh
  setopt localoptions
  BaseWidget_layout $1
  return 0
}

FormWidget_render() {
  emulate -L zsh
  setopt localoptions
  local id=$1 win=$2
  BaseWidget_render $id $win
  integer x y w h focus
  x=$(zobj_get $id x); y=$(zobj_get $id y)
  w=$(zobj_get $id w); h=$(zobj_get $id h)
  focus=$(zobj_get $id focus)
  _ztui_form_fields $id
  integer i
  local -a parts
  local line shown
  for (( i = 1; i <= ${#ZTUI_FORM_FIELDS}; i++ )); do
    line=$ZTUI_FORM_FIELDS[$i]
    ztui_widget_split_bar "$line"
    parts=("${ZTUI_WIDGET_SPLIT[@]}")
    case $parts[2] in
      toggle)
        if [[ $parts[4] == 1 ]]; then shown="[X]"; else shown="[ ]"; fi
        ;;
      numselect)
        shown="< ${parts[4]} >"
        ;;
      *)
        shown="[${parts[4]}]"
        ;;
    esac
    if (( i - 1 == focus )); then
      ztui_widget_role $win selected
    else
      ztui_widget_role $win text
    fi
    ztui_widget_text $win $(( y + i )) $(( x + 2 )) "${parts[3]}"
    ztui_widget_text $win $(( y + i )) $(( x + w - 2 - ${#shown} )) "$shown"
  done
  ztui_widget_role $win dim
  ztui_widget_text $win $(( y + h - 2 )) $(( x + 2 )) "Tab move, Enter submit, Esc cancel"
  ztui_widget_role $win window
  return 0
}

# FormWidget_handle_key <id> <key>
# tab/down: next field; up: previous field; left/right: toggle flips or
# numselect -/+ step; space: toggle flips (or a literal space in input
# fields); printable chars/backspace edit the focused input field;
# enter submits (ZOBJ_RESULT=ok, prop result holds key=value lines);
# esc cancels.
FormWidget_handle_key() {
  emulate -L zsh
  setopt localoptions
  local id=$1 key=$2
  _ztui_form_fields $id
  integer focus n
  focus=$(zobj_get $id focus)
  n=${#ZTUI_FORM_FIELDS}
  (( n == 0 )) && { ZOBJ_RESULT=none; return 0; }
  local -a parts
  ztui_widget_split_bar "${ZTUI_FORM_FIELDS[$(( focus + 1 ))]}"
  parts=("${ZTUI_WIDGET_SPLIT[@]}")
  case $key in
    tab|down)
      focus=$(( (focus + 1) % n ))
      zobj_set $id focus $focus
      ZOBJ_RESULT=none
      ;;
    up)
      focus=$(( (focus - 1 + n) % n ))
      zobj_set $id focus $focus
      ZOBJ_RESULT=none
      ;;
    left)
      case $parts[2] in
        toggle)
          parts[4]=$(( 1 - parts[4] ))
          _ztui_form_set_field $id $(( focus + 1 )) "${(j:|:)parts}"
          ;;
        numselect)
          integer step=${parts[8]:-1} v=${parts[4]} min=${parts[6]:-0}
          v=$(( v - step ))
          (( v < min )) && v=$min
          parts[4]=$v
          _ztui_form_set_field $id $(( focus + 1 )) "${(j:|:)parts}"
          ;;
      esac
      ZOBJ_RESULT=none
      ;;
    right)
      case $parts[2] in
        toggle)
          parts[4]=$(( 1 - parts[4] ))
          _ztui_form_set_field $id $(( focus + 1 )) "${(j:|:)parts}"
          ;;
        numselect)
          integer step=${parts[8]:-1} v=${parts[4]} max=${parts[7]:-100}
          v=$(( v + step ))
          (( v > max )) && v=$max
          parts[4]=$v
          _ztui_form_set_field $id $(( focus + 1 )) "${(j:|:)parts}"
          ;;
      esac
      ZOBJ_RESULT=none
      ;;
    space|" ")
      if [[ $parts[2] == toggle ]]; then
        parts[4]=$(( 1 - parts[4] ))
        _ztui_form_set_field $id $(( focus + 1 )) "${(j:|:)parts}"
      elif [[ $parts[2] == input ]]; then
        parts[4]="${parts[4]} "
        _ztui_form_set_field $id $(( focus + 1 )) "${(j:|:)parts}"
      fi
      ZOBJ_RESULT=none
      ;;
    backspace)
      if [[ $parts[2] == input ]]; then
        parts[4]=${parts[4][1,-2]}
        _ztui_form_set_field $id $(( focus + 1 )) "${(j:|:)parts}"
      fi
      ZOBJ_RESULT=none
      ;;
    enter)
      zobj_set $id result "$(FormWidget_values $id)"
      ZOBJ_RESULT=ok
      ;;
    esc)
      ZOBJ_RESULT=cancel
      ;;
    *)
      if [[ $parts[2] == input && ${#key} == 1 ]]; then
        parts[4]="${parts[4]}$key"
        _ztui_form_set_field $id $(( focus + 1 )) "${(j:|:)parts}"
      fi
      ZOBJ_RESULT=none
      ;;
  esac
  return 0
}

FormWidget_destructor() {
  emulate -L zsh
  setopt localoptions
  return 0
}
