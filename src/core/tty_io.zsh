# src/core/tty_io.zsh — /dev/tty isolation vs stdin/stdout pipe management
emulate -L zsh
setopt localoptions

# File descriptors saved while the TUI owns the terminal.
# ZTUI_TTY_FD: read/write fd on /dev/tty.
# ZTUI_STDIN_FD / ZTUI_STDOUT_FD: the original stdin/stdout, saved so
# results can still be printed to the caller's stdout after the TUI ends.
typeset -g ZTUI_TTY_FD=-1
typeset -g ZTUI_STDIN_FD=-1
typeset -g ZTUI_STDOUT_FD=-1
typeset -g ZTUI_TTY_ATTACHED=0

# ztui_tty_isatty [fd] — true when fd (default 1) is a terminal.
ztui_tty_isatty() {
  emulate -L zsh
  setopt localoptions
  local fd=${1:-1}
  [[ -t $fd ]]
}

# ztui_tty_open — open /dev/tty read/write and save the current stdin and
# stdout descriptors. Returns 1 (with a stderr diagnostic) when there is
# no controlling terminal to open.
ztui_tty_open() {
  emulate -L zsh
  setopt localoptions
  if (( ZTUI_TTY_FD >= 0 )); then
    return 0
  fi
  exec {ZTUI_STDIN_FD}<&0 || return 1
  exec {ZTUI_STDOUT_FD}>&1 || { exec {ZTUI_STDIN_FD}>&-; ZTUI_STDIN_FD=-1; return 1; }
  exec {ZTUI_TTY_FD}<>/dev/tty || {
    print -u2 "ztui: cannot open /dev/tty: no controlling terminal"
    exec {ZTUI_STDIN_FD}>&-
    exec {ZTUI_STDOUT_FD}>&-
    ZTUI_STDIN_FD=-1
    ZTUI_STDOUT_FD=-1
    ZTUI_TTY_FD=-1
    return 1
  }
  return 0
}

# ztui_tty_attach — hand stdin/stdout to /dev/tty for the curses phase.
# zcurses reads keystrokes from stdin and writes the screen to stdout,
# so both must point at the terminal while piped stdin/stdout stay saved
# on ZTUI_STDIN_FD / ZTUI_STDOUT_FD for result output.
ztui_tty_attach() {
  emulate -L zsh
  setopt localoptions
  (( ZTUI_TTY_FD >= 0 )) || ztui_tty_open || return 1
  (( ZTUI_TTY_ATTACHED )) && return 0
  exec <&$ZTUI_TTY_FD
  exec >&$ZTUI_TTY_FD
  ZTUI_TTY_ATTACHED=1
  return 0
}

# ztui_tty_attach_stdout — hand stdout only to /dev/tty, leaving stdin
# exactly as it is. Used by the gauge driver: curses output goes to the
# terminal while stdin stays the producer's pipe of percentages.
ztui_tty_attach_stdout() {
  emulate -L zsh
  setopt localoptions
  (( ZTUI_TTY_FD >= 0 )) || ztui_tty_open || return 1
  (( ZTUI_TTY_ATTACHED )) && return 0
  exec >&$ZTUI_TTY_FD
  ZTUI_TTY_ATTACHED=1
  return 0
}

# ztui_tty_detach — restore the saved stdin/stdout (results go to the
# caller's stdout again). Safe to call when not attached.
ztui_tty_detach() {
  emulate -L zsh
  setopt localoptions
  (( ZTUI_TTY_ATTACHED )) || return 0
  if (( ZTUI_STDIN_FD >= 0 )); then
    exec <&$ZTUI_STDIN_FD
  fi
  if (( ZTUI_STDOUT_FD >= 0 )); then
    exec >&$ZTUI_STDOUT_FD
  fi
  ZTUI_TTY_ATTACHED=0
  return 0
}

# ztui_tty_close — detach, then close every descriptor this file opened.
ztui_tty_close() {
  emulate -L zsh
  setopt localoptions
  ztui_tty_detach
  if (( ZTUI_TTY_FD >= 0 )); then
    exec {ZTUI_TTY_FD}>&-
    ZTUI_TTY_FD=-1
  fi
  if (( ZTUI_STDIN_FD >= 0 )); then
    exec {ZTUI_STDIN_FD}>&-
    ZTUI_STDIN_FD=-1
  fi
  if (( ZTUI_STDOUT_FD >= 0 )); then
    exec {ZTUI_STDOUT_FD}>&-
    ZTUI_STDOUT_FD=-1
  fi
  return 0
}

# ztui_tty_size — print "<lines> <cols>" from $LINES/$COLUMNS (defaults
# 24x80). No stty: spawning an external binary for this is forbidden.
ztui_tty_size() {
  emulate -L zsh
  setopt localoptions
  local lines=${LINES:-24} cols=${COLUMNS:-80}
  (( lines > 0 )) || lines=24
  (( cols > 0 )) || cols=80
  print -r -- "$lines $cols"
}
