# tests/integration/test_resize.zsh — SIGWINCH / viewport resize tests
emulate -L zsh
setopt localoptions
source "${${(%):-%x}:h:h}/test_helpers.zsh"

# What this file does and does NOT do (honest scope):
#
# A TRUE mid-run pty resize (TIOCSWINSZ on the pty master while a widget
# runs, then watching it re-render at the new size) is NOT achievable
# from pure Zsh: zpty exposes no resize operation, no zsh builtin issues
# the ioctl, and the pure-Zsh rule forbids driving it with an external
# `stty` on the slave. This file therefore does NOT fake one. Instead it
# tests every piece of the resize path that pure Zsh CAN reach, plus a
# real signal:
#   1. ztui_viewport_refresh re-reads $COLUMNS/$LINES (curses inactive).
#   2. ztui_box_center / ztui_box_clamp re-place boxes at a new size.
#   3. A real widget re-measures and re-lays-out after the viewport
#      changes (the same calls the event loop makes on a resize).
#   4. A REAL SIGWINCH delivered to this process (kill -WINCH $$) sets
#      ZTUI_RESIZE=1 through the bootstrap trap, and the loop's resize
#      response (refresh + re-layout) then re-places the widget.
#   5. A zpty smoke test proving the pty child renders centred at the
#      default 80x24 (the box top-left at 1-based row 10, col 29 for a
#      24x6 confirm box) — which also proves the pty size the child saw.
#
# TRAP NOTE: zsh traps set inside a function revert when the function
# returns (see src/core/event_loop.zsh), and the test helper loads the
# bootstrap from inside a function — so after the helper runs, the
# bootstrap WINCH trap is NOT installed in this process (verified
# 2026-12-07: `trap` lists nothing and kill -WINCH leaves ZTUI_RESIZE
# at 0). The two trap commands below are bootstrap's own lines, issued
# here at this file's TOP LEVEL, where traps persist — exactly as
# bin/ztui sources the bootstrap at top level. Only WINCH is installed:
# the test needs no INT trap, and installing one would change how the
# suite itself reacts to Ctrl-C.

zmodload zsh/zpty zsh/zselect 2>/dev/null
trap 'ztui_trap_winch' WINCH

# Child wrapper for the zpty smoke test: $1 = exit file, $2 = TERM,
# $3.. = ztui arguments. Same shape as test_interactive.zsh, local copy
# so this file also runs standalone.
_TR_CHILD="$ZTUI_TEST_TMP/tr-child.zsh"
print -r -- '#!/usr/bin/env zsh' > "$_TR_CHILD"
print -r -- 'emulate -L zsh' >> "$_TR_CHILD"
print -r -- 'local exitfile=$1 term=$2; shift 2' >> "$_TR_CHILD"
print -r -- 'export TERM=$term' >> "$_TR_CHILD"
print -r -- "zsh \"$ZTUI_TEST_ROOT/bin/ztui\" \"\$@\"" >> "$_TR_CHILD"
print -r -- 'print -r -- "$?" > "$exitfile"' >> "$_TR_CHILD"

typeset -g _TR_CAP=

_tr_drain() {
  # Append available pty output to _TR_CAP, with the same settle loop
  # as test_interactive.zsh: stop only after three empty reads, so
  # in-flight bytes are not missed.
  emulate -L zsh
  setopt localoptions
  local pty=$1 chunk empty=0
  while (( empty < 3 )); do
    if zpty -rt "$pty" chunk 2>/dev/null; then
      _TR_CAP+=$chunk
      empty=0
    else
      (( empty++ ))
      zselect -t 10
    fi
  done
}

_tr_viewport_refresh() {
  emulate -L zsh
  setopt localoptions
  # Save and restore $COLUMNS/$LINES: the refresh reads them, and the
  # suite must not leak a changed size into later files.
  local had_cols=${+COLUMNS} had_lines=${+LINES}
  local old_cols=${COLUMNS:-} old_lines=${LINES:-}
  ZTUI_CURSES_ACTIVE=0
  COLUMNS=100 LINES=40
  ztui_viewport_refresh
  t_eq "100" "$ZTUI_COLS" "viewport_refresh reads COLUMNS=100"
  t_eq "40" "$ZTUI_LINES" "viewport_refresh reads LINES=40"
  COLUMNS=120 LINES=30
  ztui_viewport_refresh
  t_eq "120" "$ZTUI_COLS" "viewport_refresh re-reads a changed COLUMNS"
  t_eq "30" "$ZTUI_LINES" "viewport_refresh re-reads a changed LINES"
  unset COLUMNS LINES
  ztui_viewport_refresh
  t_eq "80" "$ZTUI_COLS" "viewport_refresh falls back to 80 with no COLUMNS"
  t_eq "24" "$ZTUI_LINES" "viewport_refresh falls back to 24 with no LINES"
  if (( had_cols )); then COLUMNS=$old_cols; else unset COLUMNS; fi
  if (( had_lines )); then LINES=$old_lines; else unset LINES; fi
  ztui_viewport_refresh
}

_tr_box_geometry() {
  emulate -L zsh
  setopt localoptions
  COLUMNS=80 LINES=24
  ztui_viewport_refresh
  t_eq "9 28" "$(ztui_box_center 24 6)" "a 24x6 box centres at y=9 x=28 in 80x24"
  COLUMNS=100 LINES=40
  ztui_viewport_refresh
  t_eq "17 38" "$(ztui_box_center 24 6)" "the same box centres at y=17 x=38 in 100x40"
  t_eq "0 0" "$(ztui_box_center 200 100)" "a box larger than the viewport anchors at 0,0"
  COLUMNS=80 LINES=24
  ztui_viewport_refresh
  t_eq "9 28 6 24" "$(ztui_box_clamp 9 28 6 24)" "clamp leaves a fitting box alone"
  t_eq "18 56 6 24" "$(ztui_box_clamp 20 70 6 24)" "clamp pulls a box hanging off the edge back inside"
  t_eq "0 0 24 80" "$(ztui_box_clamp 0 0 100 200)" "clamp shrinks an oversized box to the viewport"
  ztui_viewport_refresh
}

_tr_layout_after_resize() {
  emulate -L zsh
  setopt localoptions
  local had_cols=${+COLUMNS} had_lines=${+LINES}
  local old_cols=${COLUMNS:-} old_lines=${LINES:-}
  COLUMNS=80 LINES=24
  ztui_viewport_refresh
  zobj_new ConfirmWidget tr_w1 "title=Confirm" "message=Are you sure?" "labels=Yes,No"
  zobj_call tr_w1 measure
  zobj_call tr_w1 layout
  t_eq "24" "$(zobj_get tr_w1 w)" "confirm measures 24 wide for 'Are you sure?'"
  t_eq "6" "$(zobj_get tr_w1 h)" "confirm measures 6 high for a one-line message"
  t_eq "28" "$(zobj_get tr_w1 x)" "confirm lays out at x=28 in 80 columns"
  t_eq "9" "$(zobj_get tr_w1 y)" "confirm lays out at y=9 in 24 lines"
  # The resize: same widget, new viewport, measure + layout again —
  # exactly what the event loop does when ZTUI_RESIZE is set.
  COLUMNS=100 LINES=40
  ztui_viewport_refresh
  zobj_call tr_w1 measure
  zobj_call tr_w1 layout
  t_eq "38" "$(zobj_get tr_w1 x)" "confirm re-lays-out at x=38 in 100 columns"
  t_eq "17" "$(zobj_get tr_w1 y)" "confirm re-lays-out at y=17 in 40 lines"
  zobj_destroy tr_w1
  if (( had_cols )); then COLUMNS=$old_cols; else unset COLUMNS; fi
  if (( had_lines )); then LINES=$old_lines; else unset LINES; fi
  ztui_viewport_refresh
}

# The WINCH test is split in two on purpose. A trap raised while a
# function runs does NOT fire inside that function in this zsh — not
# even across a 1s builtin wait (verified 2026-12-07 with kill -WINCH
# plus a poll loop and a single long zselect: the flag stayed 0 inside
# the function and became 1 the moment the function returned). So the
# signal is sent from inside _tr_winch_send, and the assertion runs at
# TOP LEVEL right after that call returns, where the handler has fired.
# In production the loop is always blocked in `zcurses input` when
# WINCH arrives, so the handler runs promptly there; the deferral is a
# property of signal delivery inside a function, not of the handler.
_tr_winch_send() {
  emulate -L zsh
  setopt localoptions
  # NOTE: `$(trap)` cannot list traps — a command-substitution subshell
  # starts with traps reset — so list them by redirecting to a file
  # (a builtin redirection runs in this shell, no subshell involved).
  trap > "$ZTUI_TEST_TMP/tr-traps.txt" 2>/dev/null
  t_contains "$(<"$ZTUI_TEST_TMP/tr-traps.txt")" "WINCH" "the WINCH trap is installed at top level"
  t_eq "0" "$ZTUI_RESIZE" "ZTUI_RESIZE starts clear"
  # A real signal to this process — not a direct handler call.
  kill -WINCH $$
}

_tr_winch_aftermath() {
  emulate -L zsh
  setopt localoptions
  local had_cols=${+COLUMNS} had_lines=${+LINES}
  local old_cols=${COLUMNS:-} old_lines=${LINES:-}
  # The event loop's resize response, driven by that flag: refresh the
  # viewport and re-lay-out the widget at the new size.
  COLUMNS=100 LINES=40
  ztui_viewport_refresh
  zobj_new ConfirmWidget tr_w2 "title=Confirm" "message=Are you sure?" "labels=Yes,No"
  zobj_call tr_w2 measure
  zobj_call tr_w2 layout
  t_eq "38" "$(zobj_get tr_w2 x)" "after WINCH + refresh, the widget re-lays-out at x=38"
  t_eq "17" "$(zobj_get tr_w2 y)" "after WINCH + refresh, the widget re-lays-out at y=17"
  zobj_destroy tr_w2
  ZTUI_RESIZE=0
  if (( had_cols )); then COLUMNS=$old_cols; else unset COLUMNS; fi
  if (( had_lines )); then LINES=$old_lines; else unset LINES; fi
  ztui_viewport_refresh
}

_tr_zpty_centred() {
  emulate -L zsh
  setopt localoptions
  # The pty child renders the confirm box centred in the 80x24 pty:
  # a 24x6 box belongs at 0-based (9, 28), i.e. the 1-based cursor
  # position ESC[10;29H for its top-left corner. That position is
  # itself the proof of the pty size the child saw.
  _TR_CAP=
  local msg="Are you sure?"
  zpty -b tr_z1 zsh "$_TR_CHILD" "$ZTUI_TEST_TMP/tr-exit-z1" xterm-256color confirm "${(q)msg}"
  zselect -t 60
  _tr_drain tr_z1
  t_contains "$_TR_CAP" "Are you sure" "the pty child renders the confirm message"
  t_contains "$_TR_CAP" $'\e[10;29H' "the confirm box top-left is at 1-based row 10, col 29 (centred in 80x24)"
  zpty -w -n tr_z1 $'\e' 2>/dev/null
  local i
  for (( i=0; i<50; i++ )); do
    [[ -f $ZTUI_TEST_TMP/tr-exit-z1 ]] && break
    zselect -t 10
  done
  _tr_drain tr_z1
  if [[ -f $ZTUI_TEST_TMP/tr-exit-z1 ]]; then
    t_eq "130" "$(<"$ZTUI_TEST_TMP/tr-exit-z1")" "ESC exits the pty child with 130"
  else
    t_fail "the pty child writes its exit file" "no exit file after ESC"
  fi
  zpty -d tr_z1 2>/dev/null
}

_tr_viewport_refresh
_tr_box_geometry
_tr_layout_after_resize
_tr_winch_send
t_eq "1" "$ZTUI_RESIZE" "a real SIGWINCH sets ZTUI_RESIZE=1"
_tr_winch_aftermath
_tr_zpty_centred
