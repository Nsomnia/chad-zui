# tests/test_helpers.zsh — Assertion helpers and shared setup for the CHAD-ZUI test suite.
emulate -L zsh
setopt localoptions

# Repo root, resolved from this file's own path (tests/test_helpers.zsh).
# run_tests.zsh sets ZTUI_TEST_ROOT first when it drives the suite; a
# unit file run on its own gets the same value from this line.
if [[ -z ${ZTUI_TEST_ROOT:-} ]]; then
  ZTUI_TEST_ROOT=${${(%):-%x}:A:h:h}
fi

# Scratch directory for test outputs. Hermetic: only /tmp and tests/ are
# ever written. run_tests.zsh owns it when driving the suite; a lone
# unit file creates its own.
if [[ -z ${ZTUI_TEST_TMP:-} ]]; then
  ZTUI_TEST_TMP=/tmp/ztui-tests-$$
  mkdir -p $ZTUI_TEST_TMP 2>/dev/null
fi

# Pass/fail counters. Guarded so sourcing this file twice (once from
# run_tests.zsh, once from a unit file) never resets the suite totals.
if (( ! ${+T_PASS} )); then
  typeset -gi T_PASS=0 T_FAIL=0 T_FILE_PASS=0 T_FILE_FAIL=0
fi

# _ztui_test_load_bootstrap — source the real bootstrap (and therefore
# every library file) once, unless it is already loaded.
_ztui_test_load_bootstrap() {
  emulate -L zsh
  setopt localoptions
  if (( ${+ZTUI_BOOTSTRAP_LOADED} )); then
    return 0
  fi
  ZTUI_ROOT=$ZTUI_TEST_ROOT
  source "$ZTUI_TEST_ROOT/src/core/bootstrap.zsh"
  return 0
}

# t_ok <label> — record one passing check.
t_ok() {
  emulate -L zsh
  setopt localoptions
  (( T_PASS++ ))
  (( T_FILE_PASS++ ))
  print -r -- "ok - $1"
  return 0
}

# t_fail <label> [detail] — record one failing check.
t_fail() {
  emulate -L zsh
  setopt localoptions
  (( T_FAIL++ ))
  (( T_FILE_FAIL++ ))
  print -r -- "not ok - $1"
  if [[ -n ${2:-} ]]; then
    print -r -- "  $2"
  fi
  return 0
}

# t_eq <expected> <actual> <label> — string equality.
t_eq() {
  emulate -L zsh
  setopt localoptions
  local expected=$1 actual=$2 label=$3
  if [[ $expected == $actual ]]; then
    t_ok "$label"
  else
    t_fail "$label" "expected [${(V)expected}] got [${(V)actual}]"
  fi
  return 0
}

# t_status <expected> <actual> <label> — numeric exit-status equality.
t_status() {
  emulate -L zsh
  setopt localoptions
  local expected=$1 actual=$2 label=$3
  if (( expected == actual )); then
    t_ok "$label"
  else
    t_fail "$label" "expected status $expected got $actual"
  fi
  return 0
}

# t_contains <haystack> <needle> <label> — literal substring check.
t_contains() {
  emulate -L zsh
  setopt localoptions
  local haystack=$1 needle=$2 label=$3
  if [[ $haystack == *"$needle"* ]]; then
    t_ok "$label"
  else
    t_fail "$label" "did not find [${(V)needle}] in [${(V)haystack[1,200]}]"
  fi
  return 0
}

# t_not_contains <haystack> <needle> <label> — literal substring absence.
t_not_contains() {
  emulate -L zsh
  setopt localoptions
  local haystack=$1 needle=$2 label=$3
  if [[ $haystack != *"$needle"* ]]; then
    t_ok "$label"
  else
    t_fail "$label" "unexpectedly found [${(V)needle}] in [${(V)haystack[1,200]}]"
  fi
  return 0
}

# t_true <label> <command...> — passes when the command exits 0.
t_true() {
  emulate -L zsh
  setopt localoptions
  local label=$1
  shift
  if "$@"; then
    t_ok "$label"
  else
    t_fail "$label" "command exited non-zero: $*"
  fi
  return 0
}

# t_false <label> <command...> — passes when the command exits non-zero.
t_false() {
  emulate -L zsh
  setopt localoptions
  local label=$1
  shift
  if "$@"; then
    t_fail "$label" "command unexpectedly exited zero: $*"
  else
    t_ok "$label"
  fi
  return 0
}

# t_note <message> — informational line, not a check.
t_note() {
  emulate -L zsh
  setopt localoptions
  print -r -- "  # $1"
  return 0
}

# _ztui_test_skip_note <reason> — note a skipped check (counts nothing).
_ztui_test_skip_note() {
  emulate -L zsh
  setopt localoptions
  print -r -- "  # SKIP: $1"
  return 0
}

_ztui_test_load_bootstrap
