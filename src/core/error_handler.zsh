# src/core/error_handler.zsh — Stack traces via $funcstack, clean zcurses teardown
emulate -L zsh
setopt localoptions

# Set to 1 while zcurses is initialised (see src/core/event_loop.zsh).
# The teardown below refuses to call `zcurses end` when curses was never
# started, so it is safe to call from any error path.
typeset -g ZTUI_CURSES_ACTIVE=0

# ztui_stack_trace [msg] — print the current call stack ($funcstack) to
# stderr, most recent call first, then the message when one is given.
ztui_stack_trace() {
  emulate -L zsh
  setopt localoptions
  local msg=$1
  [[ -n $msg ]] && print -u2 "ztui: error: $msg"
  print -u2 "ztui: stack trace:"
  local -a stack
  stack=($funcstack)
  local i frame
  for (( i = 1; i <= ${#stack}; i++ )); do
    frame=${stack[$i]}
    print -u2 "ztui:   #$(( i - 1 )) $frame"
  done
}

# ztui_teardown_curses — end the curses session when one is active and
# restore the terminal. Safe to call repeatedly and when curses never
# started; also detaches /dev/tty so later output reaches the caller.
ztui_teardown_curses() {
  emulate -L zsh
  setopt localoptions
  if (( ZTUI_CURSES_ACTIVE )); then
    zcurses delwin ztui_main 2>/dev/null
    zcurses end 2>/dev/null
    ZTUI_CURSES_ACTIVE=0
  fi
  if (( ${+functions[ztui_tty_detach]} )); then
    ztui_tty_detach 2>/dev/null
  fi
  return 0
}

# ztui_fatal [msg] [status] — print a stack trace, tear the terminal
# down cleanly, and exit. Default status is 1.
ztui_fatal() {
  emulate -L zsh
  setopt localoptions
  local msg=$1 status=${2:-1}
  ztui_stack_trace "$msg"
  ztui_teardown_curses
  exit $status
}

# ztui_error_trap_install — opt-in debugging aid: arm TRAPERR so any
# failing command prints a stack trace and tears curses down.
# NOT installed by default: zsh fires TRAPERR for routine non-zero
# statuses (optional-prop misses, input timeouts), so a global TRAPERR
# would tear the terminal down in the middle of normal operation.
# ztui_error_trap_remove disarms it again.
# ztui_error_trap_handler — the TRAPERR body, as a plain function so the
# `trap` builtin can install it. (A TRAPERR() definition here would be
# local to the loader function — see event_loop.zsh — and vanish as soon
# as it returned.)
ztui_error_trap_handler() {
  emulate -L zsh
  setopt localoptions
  ztui_stack_trace "command failed (status $?)"
  ztui_teardown_curses
  return 0
}

# ztui_error_trap_install / ztui_error_trap_remove — the error trap is
# opt-in and is armed at bootstrap top level only: set ZTUI_ERROR_TRAP=1
# before sourcing bootstrap, or run `trap 'ztui_error_trap_handler' ERR`
# at top level of your own script. These wrappers cannot install or
# remove a lasting trap from inside a function (localoptions scoping
# reverts it on return — see event_loop.zsh), so they only report the
# correct usage instead of silently doing nothing.
ztui_error_trap_install() {
  emulate -L zsh
  setopt localoptions
  print -u2 "ztui: the error trap must be armed at top level — set ZTUI_ERROR_TRAP=1 before sourcing bootstrap, or run: trap 'ztui_error_trap_handler' ERR"
  return 1
}

ztui_error_trap_remove() {
  emulate -L zsh
  setopt localoptions
  print -u2 "ztui: remove the error trap at top level with: trap - ERR"
  return 1
}
