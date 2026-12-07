# src/ui/widgets/gauge_widget.zsh — GaugeWidget: stdin-driven progress bar.
emulate -L zsh
setopt localoptions

# GaugeWidget_constructor <id> [key=value ...]
# Props: percent (0-100), status (status text), status_mode (0/1: inside an
# XXX ... XXX status block), label (heading line above the bar).
# Extends BaseWidget. Non-interactive: only ESC quits (ZOBJ_RESULT=quit).
# Feed protocol (dialog-compatible): a line holding an integer 0-100 sets
# the percentage; a line "XXX" toggles status-block mode, and the lines
# between the two XXX markers become the status text; any other line
# outside a block replaces the status text.
GaugeWidget_constructor() {
  emulate -L zsh
  setopt localoptions
  local id=$1
  shift
  BaseWidget_constructor $id "$@"
  local percent=$(zobj_get $id percent)
  [[ -z $percent ]] && zobj_set $id percent 0
  zobj_set $id status ""
  zobj_set $id status_mode 0
  ZOBJ_RESULT=none
  return 0
}

# GaugeWidget_update <id> <line> — consumes one stdin line per the protocol.
GaugeWidget_update() {
  emulate -L zsh
  setopt localoptions
  local id=$1 line=$2
  integer percent
  if [[ $line == XXX ]]; then
    if [[ $(zobj_get $id status_mode) == 1 ]]; then
      zobj_set $id status_mode 0
    else
      zobj_set $id status_mode 1
      zobj_set $id status ""
    fi
    return 0
  fi
  if [[ $(zobj_get $id status_mode) == 1 ]]; then
    local gstatus=$(zobj_get $id status)
    if [[ -z $gstatus ]]; then
      zobj_set $id status "$line"
    else
      zobj_set $id status "$gstatus"$'\n'"$line"
    fi
    return 0
  fi
  if [[ $line =~ ^[0-9]+$ ]]; then
    percent=$line
    (( percent < 0 )) && percent=0
    (( percent > 100 )) && percent=100
    zobj_set $id percent $percent
    return 0
  fi
  [[ -n $line ]] && zobj_set $id status "$line"
  return 0
}

# GaugeWidget_feed <id> [win] — reads stdin to EOF (builtin read), updating
# the gauge per line and re-rendering into $win after each line when given.
GaugeWidget_feed() {
  emulate -L zsh
  setopt localoptions
  local id=$1 win=$2
  local line
  while IFS= read -r line; do
    GaugeWidget_update $id "$line"
    [[ -n $win ]] && GaugeWidget_render $id $win
  done
  return 0
}

GaugeWidget_measure() {
  emulate -L zsh
  setopt localoptions
  local id=$1
  zobj_set $id w 60
  zobj_set $id h 7
  return 0
}

GaugeWidget_layout() {
  emulate -L zsh
  setopt localoptions
  BaseWidget_layout $1
  return 0
}

GaugeWidget_render() {
  emulate -L zsh
  setopt localoptions
  local id=$1 win=$2
  BaseWidget_render $id $win
  integer x y w h percent
  x=$(zobj_get $id x); y=$(zobj_get $id y)
  w=$(zobj_get $id w); h=$(zobj_get $id h)
  percent=$(zobj_get $id percent)
  local label=$(zobj_get $id label)
  integer row=$(( y + 1 ))
  if [[ -n $label ]]; then
    ztui_widget_role $win text
    ztui_widget_text $win $row $(( x + 2 )) "${label[1,w-4]}"
    (( row++ ))
  fi
  local -a status_lines
  status_lines=(${(f)"$(zobj_get $id status)"})
  local sline
  for sline in $status_lines; do
    [[ -z $sline ]] && continue
    ztui_widget_role $win text
    ztui_widget_text $win $row $(( x + 2 )) "${sline[1,w-4]}"
    (( row++ ))
  done
  integer bar_w=$(( w - 10 )) filled i
  (( bar_w < 4 )) && bar_w=4
  filled=$(( percent * bar_w / 100 ))
  local bar="" fill_ch="█" empty_ch="░"
  if [[ ${ZTUI_COLOR_MODE:-} == mono ]] || ! ztui_widget_utf8; then fill_ch='#'; empty_ch='-'; fi
  for (( i = 1; i <= filled; i++ )); do bar+=$fill_ch; done
  for (( i = filled + 1; i <= bar_w; i++ )); do bar+=$empty_ch; done
  integer bar_y=$(( y + h - 3 ))
  (( bar_y <= row )) && bar_y=$(( row + 1 ))
  ztui_widget_role $win gauge_fill
  ztui_widget_text $win $bar_y $(( x + 2 )) "[$bar]"
  ztui_widget_role $win text
  ztui_widget_text $win $bar_y $(( x + w - 7 )) "${percent}%"
  ztui_widget_role $win window
  return 0
}

# GaugeWidget_handle_key <id> <key> — ESC quits; all other keys ignored.
GaugeWidget_handle_key() {
  emulate -L zsh
  setopt localoptions
  local id=$1 key=$2
  case $key in
    esc) ZOBJ_RESULT=quit ;;
    *)   ZOBJ_RESULT=none ;;
  esac
  return 0
}

GaugeWidget_destructor() {
  emulate -L zsh
  setopt localoptions
  return 0
}
