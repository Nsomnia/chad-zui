#!/usr/bin/env zsh
# tests/run_tests.zsh — Master test runner for the CHAD-ZUI suite.
emulate -L zsh
setopt localoptions

# Repo root, resolved from this script's own path so the runner works
# from anywhere: `zsh tests/run_tests.zsh` from the repo root, or
# `zsh /path/to/chad-zui/tests/run_tests.zsh` from any directory.
# (Top-level code on purpose, not a function wrapper: bootstrap installs
# its SIGINT/SIGWINCH traps at top level, and traps set inside a
# function revert when that function returns.)
ZTUI_TEST_ROOT=${${0:A}:h:h}
ZTUI_TEST_TMP=/tmp/ztui-tests-$$
mkdir -p $ZTUI_TEST_TMP 2>/dev/null

source "$ZTUI_TEST_ROOT/tests/test_helpers.zsh"

print -r -- "CHAD-ZUI test suite — root: $ZTUI_TEST_ROOT"
if (( ! ZTUI_BOOTSTRAP_OK )); then
  print -r -- "WARNING: bootstrap reported missing modules: ${ZTUI_MISSING_MODULES[*]:-none listed}"
fi
if (( ${#ZTUI_BOOTSTRAP_MISSING} > 0 )); then
  print -r -- "WARNING: bootstrap could not load: ${ZTUI_BOOTSTRAP_MISSING[*]}"
fi

# Test files, in dependency order: pure-logic units first, then the
# zpty-driven integration tests (slowest, and they need a working binary).
ztui_rt_files=(
  unit/test_class_system.zsh
  unit/test_text_buffer.zsh
  unit/test_cli_parser.zsh
  unit/test_dsl_linter.zsh
  unit/test_theme.zsh
  integration/test_interactive.zsh
  integration/test_resize.zsh
)

ztui_rt_total_files=0
ztui_rt_failed_files=0
for ztui_rt_file in $ztui_rt_files; do
  (( ztui_rt_total_files++ ))
  T_FILE_PASS=0
  T_FILE_FAIL=0
  print -r -- ""
  print -r -- "== $ztui_rt_file =="
  if [[ -f $ZTUI_TEST_ROOT/tests/$ztui_rt_file ]]; then
    source "$ZTUI_TEST_ROOT/tests/$ztui_rt_file"
    ztui_rt_src_status=$?
  else
    t_fail "test file exists: $ztui_rt_file"
    ztui_rt_src_status=1
  fi
  if (( T_FILE_FAIL == 0 && ztui_rt_src_status == 0 )); then
    print -r -- "PASS $ztui_rt_file ($T_FILE_PASS checks)"
  else
    (( ztui_rt_failed_files++ ))
    print -r -- "FAIL $ztui_rt_file ($T_FILE_PASS passed, $T_FILE_FAIL failed)"
  fi
done

print -r -- ""
print -r -- "TOTAL: $T_PASS passed, $T_FAIL failed, across $ztui_rt_total_files files ($ztui_rt_failed_files files failing)"
if (( T_FAIL > 0 || ztui_rt_failed_files > 0 )); then
  exit 1
fi
exit 0
