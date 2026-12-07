# tests/unit/test_class_system.zsh — Unit tests for src/core/class_system.zsh.
emulate -L zsh
setopt localoptions

source "${${(%):-%x}:h:h}/test_helpers.zsh"

# Test-only widget classes. NoCtorWidget has no constructor at all;
# EchoWidget records its constructor args and implements a method that
# returns a value through ZOBJ_RESULT; PlainWidget inherits every
# behaviour from BaseWidget.
NoCtorWidget_dummy() { return 0; }

EchoWidget_constructor() {
  emulate -L zsh
  setopt localoptions
  local id=$1
  shift
  zobj_set "$id" ctor_args "${(j: :)@}"
  zobj_set "$id" greeting "hello"
  ZOBJ_RESULT=none
  return 0
}

EchoWidget_echo() {
  emulate -L zsh
  setopt localoptions
  local id=$1
  shift
  ZOBJ_RESULT="echo:${(j: :)@}"
  return 0
}

EchoWidget_fail() {
  emulate -L zsh
  setopt localoptions
  ZOBJ_RESULT="boom"
  return 3
}

EchoWidget_destructor() {
  emulate -L zsh
  setopt localoptions
  ZTUI_TEST_ECHO_DESTROYED=1
  return 0
}

PlainWidget_constructor() {
  emulate -L zsh
  setopt localoptions
  BaseWidget_constructor "$1"
  ZOBJ_RESULT=none
  return 0
}

_t_cs_new_and_props() {
  emulate -L zsh
  setopt localoptions
  local st out
  zobj_new NoCtorWidget cs_n1
  st=$?
  t_status 0 $st "zobj_new without a constructor returns 0"
  t_true "zobj_exists after zobj_new" zobj_exists cs_n1
  out=$(zobj_get cs_n1 class)
  t_eq "NoCtorWidget" "$out" "zobj_get class returns the class name"
  out=$(zobj_get cs_n1 id)
  t_eq "cs_n1" "$out" "zobj_get id returns the instance id"

  zobj_new EchoWidget cs_e1 "first" "second arg"
  st=$?
  t_status 0 $st "zobj_new with a constructor returns 0"
  out=$(zobj_get cs_e1 ctor_args)
  t_eq "first second arg" "$out" "constructor receives the extra arguments"
  out=$(zobj_get cs_e1 greeting)
  t_eq "hello" "$out" "constructor may set properties"

  zobj_new EchoWidget cs_e1 2>/dev/null
  st=$?
  t_status 1 $st "zobj_new on an existing id returns 1"
  out=$(zobj_get cs_e1 greeting)
  t_eq "hello" "$out" "duplicate zobj_new leaves the original instance untouched"

  zobj_new EchoWidget "bad-id" 2>/dev/null
  st=$?
  t_status 2 $st "zobj_new rejects an id with a dash"
  zobj_new EchoWidget "" 2>/dev/null
  st=$?
  t_status 2 $st "zobj_new rejects an empty id"
  zobj_new EchoWidget 2>/dev/null
  st=$?
  t_status 2 $st "zobj_new with too few arguments returns 2"
}

_t_cs_get_set() {
  emulate -L zsh
  setopt localoptions
  local st out
  zobj_set cs_n1 colour "dark blue"
  st=$?
  t_status 0 $st "zobj_set returns 0"
  out=$(zobj_get cs_n1 colour)
  t_eq "dark blue" "$out" "zobj_get returns a value with spaces"
  zobj_set cs_n1 colour "red"
  out=$(zobj_get cs_n1 colour)
  t_eq "red" "$out" "zobj_set overwrites an existing property"
  zobj_set cs_n1 empty ""
  out=$(zobj_get cs_n1 empty)
  t_eq "" "$out" "an empty property value round-trips"

  out=$(zobj_get cs_n1 no_such_key 2>/dev/null)
  st=$?
  t_status 1 $st "zobj_get on a missing key returns 1"
  t_eq "" "$out" "zobj_get on a missing key prints nothing"
  out=$(zobj_get cs_nope colour 2>/dev/null)
  st=$?
  t_status 1 $st "zobj_get on a missing instance returns 1"
  zobj_set cs_nope colour red 2>/dev/null
  st=$?
  t_status 1 $st "zobj_set on a missing instance returns 1"
  zobj_get cs_n1 2>/dev/null
  st=$?
  t_status 2 $st "zobj_get with too few arguments returns 2"
  zobj_set cs_n1 onlykey 2>/dev/null
  st=$?
  t_status 2 $st "zobj_set with too few arguments returns 2"
}

_t_cs_call() {
  emulate -L zsh
  setopt localoptions
  local st
  zobj_call cs_e1 echo one two
  st=$?
  t_status 0 $st "zobj_call returns the method status"
  t_eq "echo:one two" "$ZOBJ_RESULT" "zobj_call puts the method result in ZOBJ_RESULT"
  zobj_call cs_e1 fail
  st=$?
  t_status 3 $st "zobj_call passes a non-zero method status through"
  t_eq "boom" "$ZOBJ_RESULT" "ZOBJ_RESULT holds the failing method's result"

  zobj_call cs_e1 nosuchmethod 2>/dev/null
  st=$?
  t_status 127 $st "zobj_call on a missing method returns 127"
  t_eq "" "$ZOBJ_RESULT" "ZOBJ_RESULT is empty after a missing-method call"
  zobj_call cs_nope echo 2>/dev/null
  st=$?
  t_status 1 $st "zobj_call on a missing instance returns 1"
  zobj_call cs_e1 2>/dev/null
  st=$?
  t_status 2 $st "zobj_call with too few arguments returns 2"
}

_t_cs_inheritance() {
  emulate -L zsh
  setopt localoptions
  local st out
  zobj_new PlainWidget cs_p1 "title=Plain"
  st=$?
  t_status 0 $st "zobj_new works for a class with only a constructor"
  # PlainWidget defines no measure/layout/handle_key of its own, so the
  # dispatcher must fall back to BaseWidget_*.
  zobj_call cs_p1 measure
  st=$?
  t_status 0 $st "missing measure falls back to BaseWidget_measure"
  out=$(zobj_get cs_p1 w)
  t_eq "60" "$out" "BaseWidget_measure defaults the width to 60"
  out=$(zobj_get cs_p1 h)
  t_eq "20" "$out" "BaseWidget_measure defaults the height to 20"
  zobj_call cs_p1 layout
  st=$?
  t_status 0 $st "missing layout falls back to BaseWidget_layout"
  out=$(zobj_get cs_p1 x)
  t_eq "10" "$out" "BaseWidget_layout centres a 60-wide box in 80 columns (x=10)"
  out=$(zobj_get cs_p1 y)
  t_eq "2" "$out" "BaseWidget_layout centres a 20-high box in 24 lines (y=2)"
  zobj_call cs_p1 handle_key esc
  t_eq "cancel" "$ZOBJ_RESULT" "BaseWidget_handle_key maps esc to cancel"
  zobj_call cs_p1 handle_key enter
  t_eq "none" "$ZOBJ_RESULT" "BaseWidget_handle_key ignores other keys"
  # A class method wins over the BaseWidget fallback.
  zobj_call cs_e1 handle_key esc
  t_eq "cancel" "$ZOBJ_RESULT" "a class without handle_key still gets BaseWidget_handle_key"
}

_t_cs_destroy() {
  emulate -L zsh
  setopt localoptions
  local st
  ZTUI_TEST_ECHO_DESTROYED=0
  zobj_destroy cs_e1
  st=$?
  t_status 0 $st "zobj_destroy returns 0"
  t_eq "1" "$ZTUI_TEST_ECHO_DESTROYED" "zobj_destroy calls the class destructor"
  t_false "instance is gone after zobj_destroy" zobj_exists cs_e1
  zobj_destroy cs_e1 2>/dev/null
  st=$?
  t_status 1 $st "zobj_destroy on a missing instance returns 1"
  zobj_destroy cs_n1
  zobj_destroy cs_p1
  t_false "second instance is gone after zobj_destroy" zobj_exists cs_n1
}

_t_cs_real_widget_dispatch() {
  emulate -L zsh
  setopt localoptions
  local st
  # ConfirmWidget through the real dispatcher: focus, shortcuts, esc.
  zobj_new ConfirmWidget cs_c1 "title=Confirm" "message=Are you sure?" "labels=Yes,No"
  zobj_call cs_c1 handle_key y
  t_eq "select:yes" "$ZOBJ_RESULT" "ConfirmWidget handle_key y selects yes"
  zobj_call cs_c1 handle_key n
  t_eq "select:no" "$ZOBJ_RESULT" "ConfirmWidget handle_key n selects no"
  zobj_call cs_c1 handle_key right
  t_eq "none" "$ZOBJ_RESULT" "ConfirmWidget handle_key right moves focus without selecting"
  t_eq "1" "$(zobj_get cs_c1 focus)" "focus moved to No after right"
  zobj_call cs_c1 handle_key enter
  t_eq "select:no" "$ZOBJ_RESULT" "ConfirmWidget handle_key enter selects the focused button"
  zobj_call cs_c1 handle_key esc
  t_eq "cancel" "$ZOBJ_RESULT" "ConfirmWidget handle_key esc cancels"
  zobj_call cs_c1 handle_key left
  zobj_call cs_c1 handle_key left
  t_eq "1" "$(zobj_get cs_c1 focus)" "focus wraps around after two lefts from No"
  zobj_destroy cs_c1
  # SingleSelectWidget through the real dispatcher.
  local cs_items=$'red\ngreen\nblue'
  zobj_new SingleSelectWidget cs_s1 "title=Choose" "items=$cs_items"
  zobj_call cs_s1 handle_key down
  zobj_call cs_s1 handle_key down
  t_eq "2" "$(zobj_get cs_s1 cursor)" "SingleSelectWidget cursor moves down twice"
  zobj_call cs_s1 handle_key enter
  t_eq "select:blue" "$ZOBJ_RESULT" "SingleSelectWidget enter selects the focused item"
  zobj_call cs_s1 handle_key home
  t_eq "0" "$(zobj_get cs_s1 cursor)" "SingleSelectWidget home jumps to the first item"
  zobj_destroy cs_s1
  # MultiSelectWidget: toggle + min constraint through the dispatcher.
  local cs_mitems=$'a\nb\nc'
  zobj_new MultiSelectWidget cs_m1 "title=Pick" "items=$cs_mitems" "min=1"
  zobj_call cs_m1 handle_key space
  t_eq "100" "$(zobj_get cs_m1 selected)" "MultiSelectWidget space toggles the first item on"
  zobj_call cs_m1 handle_key enter
  t_eq "select:a" "$ZOBJ_RESULT" "MultiSelectWidget enter confirms the selection"
  zobj_call cs_m1 handle_key space
  zobj_call cs_m1 handle_key enter
  t_eq "none" "$ZOBJ_RESULT" "MultiSelectWidget enter is refused when min=1 is not met"
  t_contains "$(zobj_get cs_m1 error)" "at least 1" "MultiSelectWidget reports the min violation"
  zobj_destroy cs_m1
}

_t_cs_new_and_props
_t_cs_get_set
_t_cs_call
_t_cs_inheritance
_t_cs_destroy
_t_cs_real_widget_dispatch
