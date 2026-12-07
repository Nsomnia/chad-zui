# src/core/event_loop.zsh — Main zcurses event loop, SIGWINCH handler, input router
emulate -L zsh
setopt localoptions

# Event-loop state. ZTUI_RESULT holds the loop outcome: ok | cancel |
# select:<value> | quit | timeout. ZTUI_EVENT_STATUS is the process exit
# status the router should use (0 ok, 1 cancel, 130 ESC/SIGINT).
typeset -g ZTUI_RESIZE=0
typeset -g ZTUI_RESULT=
typeset -g ZTUI_EVENT_STATUS=0
typeset -g ZTUI_KEY=
typeset -g ZTUI_KKEY=

# ztui_trap_winch / ztui_trap_int — signal handlers for SIGWINCH and
# SIGINT. Installed by bootstrap, at top level, with the `trap` builtin.
#
# WHY NOT TRAPWINCH()/TRAPINT() functions, and why not an installer
# function: zsh treats a TRAPxxx function defined inside another function
# as local to that function's execution, and bootstrap sources every
# library file from inside _ztui_bootstrap_load_libraries — so TRAPxxx
# definitions in a library file vanish the moment the loader returns
# (verified: ${+functions[TRAPINT]} was 0 inside the event loop, and
# Ctrl-C killed the process instead of running the handler). The same
# scoping applies to the `trap` builtin: with localoptions in effect
# (every library file runs under `emulate -L zsh`), a trap set inside a
# function reverts when that function returns (verified — even
# `setopt nolocaloptions` inside the function does not save it). Only a
# `trap` call at top level of a sourced file, or at top level of the main
# script, persists. So the handlers below are plain functions, and the
# `trap 'ztui_trap_int' INT` / `trap 'ztui_trap_winch' WINCH` calls live
# at the bottom of src/core/bootstrap.zsh. There is deliberately no
# ztui_traps_install() — it could not work.
#
# ztui_trap_winch — terminal resized: just set the flag. The loop re-reads
# the size and re-lays-out on the next tick, so a resize never interrupts
# a render halfway through.
ztui_trap_winch() {
  emulate -L zsh
  setopt localoptions
  ZTUI_RESIZE=1
}

# ztui_trap_int — Ctrl-C / SIGINT. Inside curses: tear the terminal down
# and exit 130. Outside curses: return 130, which makes zsh abort the
# running command and exit the script.
ztui_trap_int() {
  emulate -L zsh
  setopt localoptions
  if (( ZTUI_CURSES_ACTIVE )); then
    ztui_teardown_curses
    exit 130
  fi
  return 130
}

# ztui_event_decode <char> <kkey> — map a raw zcurses input pair to the
# symbolic key name widgets expect. Used directly; Agent B's
# ztui_key_decode takes over when it exists (same output vocabulary).
# kkey (keypad mode) wins over char; Enter arrives as a newline char.
ztui_event_decode() {
  emulate -L zsh
  setopt localoptions
  local ch=$1 kkey=$2
  if [[ -n $kkey ]]; then
    case ${kkey:l} in
      up) print -r -- up ;;
      down) print -r -- down ;;
      left) print -r -- left ;;
      right) print -r -- right ;;
      home) print -r -- home ;;
      end) print -r -- end ;;
      ppage) print -r -- pgup ;;
      npage) print -r -- pgdn ;;
      backspace) print -r -- backspace ;;
      dc) print -r -- delete ;;
      *) print -r -- ${kkey:l} ;;
    esac
    return 0
  fi
  case $ch in
    $'\n'|$'\r') print -r -- enter ;;
    $'\t') print -r -- tab ;;
    ' ') print -r -- space ;;
    $'\e') print -r -- esc ;;
    $'\001') print -r -- ctrl_a ;;
    $'\005') print -r -- ctrl_e ;;
    $'\027') print -r -- ctrl_w ;;
    $'\025') print -r -- ctrl_u ;;
    $'\003') print -r -- ctrl_c ;;
    $'\004') print -r -- ctrl_d ;;
    $'\013') print -r -- ctrl_k ;;
    $'\016') print -r -- ctrl_n ;;
    $'\020') print -r -- ctrl_p ;;
    $'\177'|$'\010') print -r -- backspace ;;
    *) print -r -- "$ch" ;;
  esac
}

# ztui_event_key_decode — decode the globals ZTUI_KEY / ZTUI_KKEY set by
# `zcurses input`, preferring Agent B's ztui_key_decode when sourced.
ztui_event_key_decode() {
  emulate -L zsh
  setopt localoptions
  if (( ${+functions[ztui_key_decode]} )); then
    ztui_key_decode "$ZTUI_KEY" "$ZTUI_KKEY"
  else
    ztui_event_decode "$ZTUI_KEY" "$ZTUI_KKEY"
  fi
}

# _ztui_event_main_window — (re)create the ztui_main window at the current
# viewport size. Returns 1 when curses is not usable.
_ztui_event_main_window() {
  emulate -L zsh
  setopt localoptions
  if (( ${+functions[ztui_viewport_refresh]} )); then
    ztui_viewport_refresh
  else
    local size
    size=$(ztui_tty_size)
    ZTUI_LINES=${size%% *}
    ZTUI_COLS=${size##* }
  fi
  (( ZTUI_LINES > 0 )) || ZTUI_LINES=24
  (( ZTUI_COLS > 0 )) || ZTUI_COLS=80
  zcurses delwin ztui_main 2>/dev/null
  zcurses addwin ztui_main $ZTUI_LINES $ZTUI_COLS 0 0 || return 1
  return 0
}

# ztui_event_begin — attach /dev/tty, initialise curses and create the
# ztui_main window at the current viewport size. Shared by ztui_event_loop
# and by drivers that own their own loop (spinner, gauge). Returns 1 when
# no controlling terminal exists or curses cannot start.
ztui_event_begin() {
  emulate -L zsh
  setopt localoptions
  ztui_tty_attach || { print -u2 "ztui: no controlling terminal for TUI"; return 1; }
  zcurses init || { print -u2 "ztui: zcurses init failed"; ztui_tty_detach; return 1; }
  ZTUI_CURSES_ACTIVE=1
  _ztui_event_main_window || {
    print -u2 "ztui: cannot create main window"
    ztui_teardown_curses
    return 1
  }
  return 0
}

# ztui_event_finish — tear the curses session down and restore the
# terminal (the counterpart of ztui_event_begin). Always succeeds.
ztui_event_finish() {
  emulate -L zsh
  setopt localoptions
  ztui_teardown_curses
  return 0
}

# ztui_event_loop <widget_id> — run a widget until it returns a terminal
# result. zcurses init, ztui_main sized to the viewport, then: render,
# read one key in keypad mode, decode it, dispatch handle_key. ok /
# cancel / select:* / quit break the loop; a resize rebuilds the window
# and re-lays-out the widget. On a timeout tick (widget `timeout` prop,
# in seconds) the widget's <Class>_tick is called first when one exists
# (MsgBoxWidget uses it for --timeout); otherwise the widget gets a
# `timeout` key. On exit curses ends, the terminal is restored, the
# outcome is in global ZTUI_RESULT and the exit status in
# ZTUI_EVENT_STATUS (also the function's return status).
ztui_event_loop() {
  emulate -L zsh
  setopt localoptions
  if (( $# < 1 )); then
    print -u2 "ztui_event_loop: usage: ztui_event_loop <widget_id>"
    return 2
  fi
  local id=$1
  zobj_exists "$id" || { print -u2 "ztui_event_loop: no widget [$id]"; return 1; }
  local class
  class=$(zobj_get "$id" class 2>/dev/null) || class=
  ZTUI_RESULT=
  ZTUI_EVENT_STATUS=0
  ZTUI_RESIZE=0

  ztui_event_begin || return 1

  # Per-widget input timeout (whole seconds) when the widget defines one:
  # a positive `timeout` prop makes `zcurses input` return status 1 with
  # empty keys after that long, which the loop turns into a tick.
  local timeout_s
  timeout_s=$(zobj_get "$id" timeout 2>/dev/null) || timeout_s=
  if [[ -n $timeout_s && $timeout_s == <-> && $timeout_s -gt 0 ]]; then
    zcurses timeout ztui_main $(( timeout_s * 1000 ))
  else
    zcurses timeout ztui_main -1
  fi

  zobj_call "$id" measure
  zobj_call "$id" layout

  local key tick_fn
  tick_fn="${class}_tick"
  while true; do
    if (( ZTUI_RESIZE )); then
      ZTUI_RESIZE=0
      _ztui_event_main_window
      zcurses resize $ZTUI_LINES $ZTUI_COLS 2>/dev/null
      zobj_call "$id" layout
    fi
    zobj_call "$id" render ztui_main
    zcurses refresh ztui_main 2>/dev/null
    zcurses refresh 2>/dev/null
    ZTUI_KEY=
    ZTUI_KKEY=
    if zcurses input ztui_main ZTUI_KEY ZTUI_KKEY; then
      key=$(ztui_event_key_decode)
    else
      # Input returned non-zero: with a timeout set this is a tick.
      if (( ZTUI_RESIZE )); then
        # Interrupted by SIGWINCH, not a real tick: rebuild the window.
        continue
      fi
      if [[ -n $class ]] && (( ${+functions[$tick_fn]} )); then
        $tick_fn "$id"
        case $ZOBJ_RESULT in
          ok|select:*|cancel|quit|timeout)
            ZTUI_RESULT=$ZOBJ_RESULT
            case $ZOBJ_RESULT in
              ok|select:*|timeout) ZTUI_EVENT_STATUS=0 ;;
              *) ZTUI_EVENT_STATUS=1 ;;
            esac
            ztui_event_finish
            return $ZTUI_EVENT_STATUS
            ;;
        esac
      fi
      key=timeout
    fi
    if [[ $key == esc || $key == ctrl_c ]]; then
      # ESC, and Ctrl-C when it arrives as a byte (curses raw mode leaves
      # ISIG off, so no SIGINT is generated for it; TRAPINT covers the
      # case where ISIG is on and a real SIGINT arrives).
      ZTUI_RESULT=cancel
      ZTUI_EVENT_STATUS=130
      break
    fi
    zobj_call "$id" handle_key "$key"
    case $ZOBJ_RESULT in
      ok)
        ZTUI_RESULT=ok
        ZTUI_EVENT_STATUS=0
        break
        ;;
      select:*)
        ZTUI_RESULT=$ZOBJ_RESULT
        ZTUI_EVENT_STATUS=0
        break
        ;;
      cancel)
        ZTUI_RESULT=cancel
        ZTUI_EVENT_STATUS=1
        break
        ;;
      quit)
        ZTUI_RESULT=quit
        ZTUI_EVENT_STATUS=1
        break
        ;;
      timeout)
        ZTUI_RESULT=timeout
        ZTUI_EVENT_STATUS=0
        break
        ;;
      *)
        # none (or anything else): keep looping.
        ;;
    esac
  done

  ztui_event_finish
  return $ZTUI_EVENT_STATUS
}
