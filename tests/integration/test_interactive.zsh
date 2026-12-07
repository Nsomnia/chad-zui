# tests/integration/test_interactive.zsh — zpty-driven tests against the REAL binary
emulate -L zsh
setopt localoptions
source "${${(%):-%x}:h:h}/test_helpers.zsh"

# Runs bin/ztui inside a pty (zsh/zpty) and drives it with exact
# keystrokes. No stubs: the child is the real binary, the real bootstrap,
# the real widgets and the real event loop.
#
# TERMINAL NOTE — arrow keys and TERM: this driver plays the part of the
# terminal, so it must send the key sequence a real terminal would send
# in the mode ncurses selected. zcurses reads keys in keypad mode and
# ncurses emits smkx on init, so a real terminal sends application-mode
# sequences: TERM=xterm-256color wants \EOA / \EOB / \EOC / \EOD, while
# TERM=linux wants \E[A / \E[B / \E[C / \E[D (its terminfo defines the
# cursor keys that way). Sending the wrong form delivers a bare ESC to
# the event loop, which cancels the widget — that is the driver lying
# about the terminal, not a framework bug (verified 2026-12-07: \EOB
# under xterm-256color decodes to kkey=DOWN, \E[B under linux decodes
# the same). Each arrow test below uses the sequence matching its TERM.
# The child wrapper takes $TERM as an argument so each test picks its own.
#
# A second TERM difference: xterm-256color uses the alternate screen
# (teardown emits ?1049l), while linux does not (endwin just moves the
# cursor to the bottom line, ESC[<LINES>;1H). _ti_tail handles both.
#
# Proven zpty pattern (verified 2026-12-07): spawn non-blocking with
# `zpty -b`; zpty concatenates its args with spaces and evals them, so
# every spawned argument is ${ (q) }-quoted; send exact bytes with
# `zpty -w -n` (plain -w appends a newline); poll output with
# `zpty -rt name out` in a loop (plain -r blocks — curses output has no
# newline at first); `zpty -t name` tests whether the command still
# runs. Exit status is NOT exposed by zpty, so the child wrapper runs
# the binary and writes $? to an exit file.

zmodload zsh/zpty zsh/zselect 2>/dev/null

# Child wrapper: $1 = exit file, $2 = TERM, $3.. = ztui arguments.
# Written once into $ZTUI_TEST_TMP with the repo root baked in.
_TI_CHILD="$ZTUI_TEST_TMP/ti-child.zsh"
print -r -- '#!/usr/bin/env zsh' > "$_TI_CHILD"
print -r -- 'emulate -L zsh' >> "$_TI_CHILD"
print -r -- 'local exitfile=$1 term=$2; shift 2' >> "$_TI_CHILD"
print -r -- 'export TERM=$term' >> "$_TI_CHILD"
print -r -- "zsh \"$ZTUI_TEST_ROOT/bin/ztui\" \"\$@\"" >> "$_TI_CHILD"
print -r -- 'print -r -- "$?" > "$exitfile"' >> "$_TI_CHILD"

typeset -g _TI_CAP= _TI_EXIT=

_ti_spawn() {
  # _ti_spawn <pty> <term> <ztui args...> — start the binary in a pty.
  emulate -L zsh
  setopt localoptions
  local pty=$1 term=$2
  shift 2
  _TI_CAP=
  _TI_EXIT=
  zpty -b "$pty" zsh "$_TI_CHILD" "$ZTUI_TEST_TMP/ti-exit-$pty" "$term" "${(q)@}"
}

_ti_drain() {
  # _ti_drain <pty> — append all available pty output to _TI_CAP.
  # A single `zpty -rt` returns what has arrived so far and then reports
  # nothing, even when more bytes (a re-render, the teardown) are still
  # in flight — so keep polling with a short settle: stop only after
  # three consecutive empty reads.
  emulate -L zsh
  setopt localoptions
  local pty=$1 chunk empty=0
  while (( empty < 3 )); do
    if zpty -rt "$pty" chunk 2>/dev/null; then
      _TI_CAP+=$chunk
      empty=0
    else
      (( empty++ ))
      zselect -t 10
    fi
  done
}

_ti_render_wait() {
  # _ti_render_wait <pty> — give the widget time to render, then drain.
  emulate -L zsh
  setopt localoptions
  zselect -t 60
  _ti_drain "$1"
}

_ti_send() {
  # _ti_send <pty> <key...> — send exact keystrokes, briefly apart so
  # the event loop processes each one.
  emulate -L zsh
  setopt localoptions
  local pty=$1 k
  shift
  for k in "$@"; do
    zpty -w -n "$pty" "$k" 2>/dev/null
    zselect -t 15
  done
}

_ti_wait_exit() {
  # _ti_wait_exit <pty> [tenths] — wait up to 5s for the child to exit.
  # The reliable signal is the exit file the child wrapper writes, not
  # `zpty -t`: in this zsh build -t keeps reporting the pty as running
  # long after the child has exited and written its status.
  emulate -L zsh
  setopt localoptions
  local pty=$1 tenths=${2:-50} i
  for (( i=0; i<tenths; i++ )); do
    [[ -f $ZTUI_TEST_TMP/ti-exit-$pty ]] && return 0
    zselect -t 10
  done
  return 1
}

_ti_finish() {
  # _ti_finish <pty> — wait for exit, drain the rest, read the exit file.
  emulate -L zsh
  setopt localoptions
  local pty=$1
  if _ti_wait_exit "$pty"; then
    t_true "the $pty child exits on its own"
  else
    t_fail "the $pty child exits on its own" "still running after 5s"
  fi
  _ti_drain "$pty"
  if [[ -f $ZTUI_TEST_TMP/ti-exit-$pty ]]; then
    _TI_EXIT=$(<"$ZTUI_TEST_TMP/ti-exit-$pty")
  else
    _TI_EXIT=
    t_fail "the $pty exit file exists" "child never wrote its exit status"
  fi
  zpty -d "$pty" 2>/dev/null
}

_ti_tail() {
  # Print the output after curses teardown: everything before it is the
  # rendered widget, everything after it is the result the binary prints
  # once curses has torn down. Two teardown shapes, by TERM: the
  # alternate-screen exit (?1049l) on xterm-256color, or the cursor move
  # to the bottom line (ESC[<LINES>;1H) on linux, which has no alternate
  # screen. When neither marker is present, print the whole capture.
  emulate -L zsh
  setopt localoptions extendedglob
  local tail=$_TI_CAP
  if [[ $tail == *\?1049l* ]]; then
    tail=${tail##*\?1049l}
  elif [[ $tail == *$'\e'\[[0-9]##\;1H* ]]; then
    tail=${tail##*$'\e'\[[0-9]##\;1H}
  fi
  print -r -- "$tail"
}

_ti_stripped() {
  # Print the whole capture with ANSI escape sequences and carriage
  # returns removed. Curses draws each character with cursor moves and
  # attribute changes in between, so a typed word never appears
  # contiguously in the raw stream ("hello" is drawn one letter at a
  # time); after stripping, the drawn text reads as plain text.
  emulate -L zsh
  setopt localoptions extendedglob
  local s=$_TI_CAP
  s=${s//$'\e'\[[0-9;?]#([A-Za-z])/}
  s=${s//$'\e'\(?/}
  s=${s//$'\e'\)?/}
  s=${s//$'\e'[=>]/}
  s=${s//$'\r'/}
  print -r -- "$s"
}

_ti_confirm() {
  emulate -L zsh
  setopt localoptions
  # confirm: y -> 0, n -> 1, Enter on Yes -> 0, ESC -> 130.
  _ti_spawn ti_c1 xterm-256color confirm "Are you sure?"
  _ti_render_wait ti_c1
  t_contains "$_TI_CAP" "Are you sure" "confirm renders its message"
  _ti_send ti_c1 $'y'
  _ti_finish ti_c1
  t_eq "0" "$_TI_EXIT" "confirm y exits 0"

  _ti_spawn ti_c2 xterm-256color confirm "Are you sure?"
  _ti_render_wait ti_c2
  _ti_send ti_c2 $'n'
  _ti_finish ti_c2
  t_eq "1" "$_TI_EXIT" "confirm n exits 1"

  _ti_spawn ti_c3 xterm-256color confirm "Are you sure?"
  _ti_render_wait ti_c3
  _ti_send ti_c3 $'\r'
  _ti_finish ti_c3
  t_eq "0" "$_TI_EXIT" "confirm Enter on the focused Yes exits 0"

  _ti_spawn ti_c4 xterm-256color confirm "Are you sure?"
  _ti_render_wait ti_c4
  _ti_send ti_c4 $'\e'
  _ti_finish ti_c4
  t_eq "130" "$_TI_EXIT" "confirm ESC exits 130"

  _ti_spawn ti_c5 linux confirm "Are you sure?"
  _ti_render_wait ti_c5
  _ti_send ti_c5 $'\e[C' $'\r'
  _ti_finish ti_c5
  t_eq "1" "$_TI_EXIT" "confirm Right then Enter selects No and exits 1"
}

_ti_choose() {
  emulate -L zsh
  setopt localoptions
  # choose: Down Down Enter picks the third item (blue).
  _ti_spawn ti_h1 linux choose red green blue
  _ti_render_wait ti_h1
  t_contains "$_TI_CAP" "red" "choose renders its items"
  _ti_send ti_h1 $'\e[B' $'\e[B' $'\r'
  _ti_finish ti_h1
  t_eq "0" "$_TI_EXIT" "choose Down Down Enter exits 0"
  t_contains "$(_ti_tail)" "blue" "choose Down Down Enter prints blue"
}

_ti_xterm_arrows() {
  emulate -L zsh
  setopt localoptions
  # choose under xterm-256color: the terminal sends APPLICATION-mode
  # sequences (\EOB for Down) once ncurses has emitted smkx, so the
  # driver sends those — not the normal-mode \E[B (see the TERMINAL
  # NOTE above). Same scenario as _ti_choose, other TERM.
  _ti_spawn ti_x1 xterm-256color choose red green blue
  _ti_render_wait ti_x1
  _ti_send ti_x1 $'\eOB' $'\eOB' $'\r'
  _ti_finish ti_x1
  t_eq "0" "$_TI_EXIT" "choose Down Down Enter exits 0 on xterm-256color"
  t_contains "$(_ti_tail)" "blue" "choose Down Down Enter prints blue on xterm-256color"
}

_ti_input() {
  emulate -L zsh
  setopt localoptions
  # input: typing then Enter prints the typed text, exit 0; ESC -> 130.
  _ti_spawn ti_i1 xterm-256color input
  _ti_render_wait ti_i1
  _ti_send ti_i1 'hello'
  zselect -t 30
  _ti_drain ti_i1
  # Curses only emits the cells that changed per re-render, so the word
  # is fragmented across renders in the stripped stream ("h" … "ello")
  # and never appears whole mid-edit; assert each typed letter reached
  # the render. The whole word is asserted on the result below.
  local stripped=$(_ti_stripped)
  local L
  for L in h e l o; do
    t_contains "$stripped" "$L" "input render shows the typed '$L'"
  done
  _ti_send ti_i1 $'\r'
  _ti_finish ti_i1
  t_eq "0" "$_TI_EXIT" "input Enter exits 0"
  t_contains "$(_ti_tail)" "hello" "input Enter prints the typed text"

  _ti_spawn ti_i2 xterm-256color input
  _ti_render_wait ti_i2
  _ti_send ti_i2 $'\e'
  _ti_finish ti_i2
  t_eq "130" "$_TI_EXIT" "input ESC exits 130"
}

_ti_multiselect() {
  emulate -L zsh
  setopt localoptions
  # multiselect: Space toggles red on, Down moves, Space toggles green
  # on, Enter confirms red+green (not blue).
  _ti_spawn ti_m1 linux multiselect red green blue
  _ti_render_wait ti_m1
  t_contains "$_TI_CAP" "red" "multiselect renders its items"
  _ti_send ti_m1 ' ' $'\e[B' ' ' $'\r'
  _ti_finish ti_m1
  t_eq "0" "$_TI_EXIT" "multiselect Space Down Space Enter exits 0"
  local tail=$(_ti_tail)
  t_contains "$tail" "red" "multiselect prints red"
  t_contains "$tail" "green" "multiselect prints green"
  t_not_contains "$tail" "blue" "multiselect does not print the untoggled blue"
}

_ti_msgbox() {
  emulate -L zsh
  setopt localoptions
  # msgbox --timeout 1 exits 0 with no keypress at all; Enter exits 0.
  _ti_spawn ti_g1 xterm-256color msgbox --timeout 1 "Hello there"
  _ti_render_wait ti_g1
  t_contains "$_TI_CAP" "Hello there" "msgbox renders its text"
  _ti_finish ti_g1
  t_eq "0" "$_TI_EXIT" "msgbox --timeout 1 exits 0 with no keypress"

  _ti_spawn ti_g2 xterm-256color msgbox "Hello there"
  _ti_render_wait ti_g2
  _ti_send ti_g2 $'\r'
  _ti_finish ti_g2
  t_eq "0" "$_TI_EXIT" "msgbox Enter exits 0"
}

_ti_numselect() {
  emulate -L zsh
  setopt localoptions
  # numselect: value 5, Up adds the step (1), Enter confirms 6.
  _ti_spawn ti_n1 linux numselect --value 5 --min 0 --max 100 --step 1
  _ti_render_wait ti_n1
  _ti_send ti_n1 $'\e[A' $'\r'
  _ti_finish ti_n1
  t_eq "0" "$_TI_EXIT" "numselect Up Enter exits 0"
  t_contains "$(_ti_tail)" "6" "numselect Up from 5 prints 6"
}

_ti_binary_smoke() {
  emulate -L zsh
  setopt localoptions
  # The binary itself (not just ztui_main in-process): --version, --help,
  # no-args. These run without a pty; stdout is captured to a file.
  local out=$ZTUI_TEST_TMP/ti-smoke.out
  zsh "$ZTUI_TEST_ROOT/bin/ztui" --version >"$out" 2>&1
  t_eq "0" "$?" "binary --version exits 0"
  t_contains "$(<$out)" "0.1.0" "binary --version prints the version"
  zsh "$ZTUI_TEST_ROOT/bin/ztui" --help >"$out" 2>&1
  t_eq "2" "$?" "binary --help exits 2"
  t_contains "$(<$out)" "confirm" "binary --help lists the confirm mode"
  zsh "$ZTUI_TEST_ROOT/bin/ztui" >"$out" 2>&1
  t_eq "2" "$?" "binary with no args exits 2"
}

_ti_binary_smoke
_ti_confirm
_ti_choose
_ti_xterm_arrows
_ti_input
_ti_multiselect
_ti_msgbox
_ti_numselect
