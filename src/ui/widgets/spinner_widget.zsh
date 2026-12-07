# src/ui/widgets/spinner_widget.zsh — SpinnerWidget: animated wait indicator.
emulate -L zsh
setopt localoptions

# SpinnerWidget_constructor <id> [key=value ...]
# Props: command (shell command string to run in the background),
# frames (animation frames, default "|/-\"), frame (current frame index),
# pid (background pid, 0 when not running), exit_status (-1 while running),
# started / last_tick ($EPOCHREALTIME values), interval (seconds between
# frames, default 0.1). Extends BaseWidget.
# Result: ok when the command exits 0, cancel when it exits non-zero;
# exit_status always holds the real exit code. ESC kills the command and
# returns quit.
SpinnerWidget_constructor() {
  emulate -L zsh
  setopt localoptions
  local id=$1
  shift
  BaseWidget_constructor $id "$@"
  local frames=$(zobj_get $id frames)
  [[ -z $frames ]] && zobj_set $id frames '|/-\'
  zobj_set $id frame 0
  zobj_set $id pid 0
  zobj_set $id exit_status -1
  local interval=$(zobj_get $id interval)
  [[ -z $interval ]] && zobj_set $id interval 0.1
  zobj_set $id started 0
  zobj_set $id last_tick 0
  ZOBJ_RESULT=none
  return 0
}

# SpinnerWidget_start <id> — launches the command in the background
# (builtin eval + $!), records pid/started. Returns 1 when no command set.
SpinnerWidget_start() {
  emulate -L zsh
  setopt localoptions
  local id=$1
  local cmd=$(zobj_get $id command)
  if [[ -z $cmd ]]; then
    print -u2 "SpinnerWidget: no command set"
    return 1
  fi
  eval "$cmd &"
  local pid=$!
  zobj_set $id pid $pid
  zobj_set $id exit_status -1
  if (( ${+EPOCHREALTIME} )); then
    zobj_set $id started $EPOCHREALTIME
    zobj_set $id last_tick $EPOCHREALTIME
  fi
  return 0
}

# SpinnerWidget_tick <id> — advances the frame when one interval has
# elapsed since the last tick (driven by $EPOCHREALTIME).
SpinnerWidget_tick() {
  emulate -L zsh
  setopt localoptions
  local id=$1
  zmodload zsh/datetime 2>/dev/null
  (( ${+EPOCHREALTIME} )) || return 0
  local frames=$(zobj_get $id frames)
  integer frame last_int
  frame=$(zobj_get $id frame)
  local now=$EPOCHREALTIME last=$(zobj_get $id last_tick) interval=$(zobj_get $id interval)
  local elapsed=$(( now - last ))
  # Float comparison via zsh arithmetic (floats supported natively).
  if (( elapsed >= interval )); then
    frame=$(( (frame + 1) % ${#frames} ))
    zobj_set $id frame $frame
    zobj_set $id last_tick $now
  fi
  return 0
}

# SpinnerWidget_poll <id> — returns 0 when the command has finished
# (reaps it with wait, records exit_status, sets ZOBJ_RESULT ok/cancel),
# 1 while it is still running.
SpinnerWidget_poll() {
  emulate -L zsh
  setopt localoptions
  local id=$1
  integer pid
  pid=$(zobj_get $id pid)
  (( pid > 0 )) || return 0
  if kill -0 $pid 2>/dev/null; then
    ZOBJ_RESULT=none
    return 1
  fi
  wait $pid
  integer st=$?
  zobj_set $id exit_status $st
  zobj_set $id pid 0
  if (( st == 0 )); then
    ZOBJ_RESULT=ok
  else
    ZOBJ_RESULT=cancel
  fi
  return 0
}

# SpinnerWidget_run <id> [win] — start, then poll/tick/render until the
# command finishes. Returns the command exit status (0 on success).
SpinnerWidget_run() {
  emulate -L zsh
  setopt localoptions
  local id=$1 win=$2
  SpinnerWidget_start $id || return 1
  zmodload zsh/zselect 2>/dev/null
  while true; do
    SpinnerWidget_tick $id
    [[ -n $win ]] && SpinnerWidget_render $id $win
    if SpinnerWidget_poll $id; then
      break
    fi
    # zselect -t is in hundredths of a second: 10 == 0.1s.
    # (zselect is a module builtin: test ${+builtins[...]}, not commands.)
    if (( ${+builtins[zselect]} )); then
      zselect -t 10 2>/dev/null
    fi
  done
  integer st
  st=$(zobj_get $id exit_status)
  return $st
}

SpinnerWidget_measure() {
  emulate -L zsh
  setopt localoptions
  local id=$1
  zobj_set $id w 50
  zobj_set $id h 5
  return 0
}

SpinnerWidget_layout() {
  emulate -L zsh
  setopt localoptions
  BaseWidget_layout $1
  return 0
}

SpinnerWidget_render() {
  emulate -L zsh
  setopt localoptions
  local id=$1 win=$2
  BaseWidget_render $id $win
  integer x y w h frame
  x=$(zobj_get $id x); y=$(zobj_get $id y)
  w=$(zobj_get $id w); h=$(zobj_get $id h)
  frame=$(zobj_get $id frame)
  local frames=$(zobj_get $id frames)
  local glyph=${frames[frame+1]}
  local cmd=$(zobj_get $id command)
  integer st
  st=$(zobj_get $id exit_status)
  ztui_widget_role $win text
  if (( st >= 0 )); then
    ztui_widget_text $win $(( y + 2 )) $(( x + 2 )) "Done (exit $st)"
  else
    ztui_widget_text $win $(( y + 2 )) $(( x + 2 )) "$glyph ${cmd[1,w-8]}"
  fi
  ztui_widget_role $win window
  return 0
}

# SpinnerWidget_handle_key <id> <key> — ESC kills the running command
# (builtin kill) and returns quit.
SpinnerWidget_handle_key() {
  emulate -L zsh
  setopt localoptions
  local id=$1 key=$2
  case $key in
    esc)
      integer pid
      pid=$(zobj_get $id pid)
      (( pid > 0 )) && kill $pid 2>/dev/null
      wait $pid 2>/dev/null
      zobj_set $id pid 0
      zobj_set $id exit_status 130
      ZOBJ_RESULT=quit
      ;;
    *)
      ZOBJ_RESULT=none
      ;;
  esac
  return 0
}

SpinnerWidget_destructor() {
  emulate -L zsh
  setopt localoptions
  return 0
}
