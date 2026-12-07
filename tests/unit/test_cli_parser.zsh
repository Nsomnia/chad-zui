# tests/unit/test_cli_parser.zsh — Unit tests for src/cli/router.zsh and src/cli/pipe_ingestor.zsh.
emulate -L zsh
setopt localoptions

source "${${(%):-%x}:h:h}/test_helpers.zsh"

# _cp_run_main <args...> — run ztui_main capturing stdout+stderr to a
# file (so help output can be asserted on) and print the exit status.
# The capture file is $ZTUI_TEST_TMP/cli-main.out.
_cp_run_main() {
  emulate -L zsh
  setopt localoptions
  ztui_main "$@" >"$ZTUI_TEST_TMP/cli-main.out" 2>&1
  print -r -- $?
}

_t_cp_parse_valued() {
  emulate -L zsh
  setopt localoptions
  local st
  ztui_router_parse --title "My Title" --timeout 5 --theme modern_dark --min 1 --max 3 foo bar
  st=$?
  t_status 0 $st "router_parse accepts valued options and positionals"
  t_eq "My Title" "$ZTUI_TITLE" "separate-form --title is resolved"
  t_eq "modern_dark" "$ZTUI_THEME_NAME" "separate-form --theme is resolved"
  t_eq "5" "$ZTUI_TIMEOUT" "separate-form --timeout is resolved"
  t_eq "1" "${ZTUI_OPTS[--min]}" "--min is stored"
  t_eq "3" "${ZTUI_OPTS[--max]}" "--max is stored"
  t_eq "foo bar" "${ZTUI_ARGS[*]}" "positionals survive option parsing in order"

  ztui_router_parse --title=EqualsForm
  t_eq "EqualsForm" "$ZTUI_TITLE" "equals-form --title=value is resolved"
  ztui_router_parse --output-separator ", " a b
  t_eq ", " "${ZTUI_OPTS[--output-separator]}" "--output-separator keeps its value"
  ztui_router_parse --value "pre filled" --placeholder "Type here" --char-limit 12 --validate "^[a-z]+$"
  t_eq "pre filled" "${ZTUI_OPTS[--value]}" "--value is stored"
  t_eq "Type here" "${ZTUI_OPTS[--placeholder]}" "--placeholder is stored"
  t_eq "12" "${ZTUI_OPTS[--char-limit]}" "--char-limit is stored"
  t_eq "^[a-z]+$" "${ZTUI_OPTS[--validate]}" "--validate is stored"

  ztui_router_parse
  t_eq "" "$ZTUI_TITLE" "no options leaves the title empty"
  t_eq "dialog_classic" "$ZTUI_THEME_NAME" "no options leaves the theme at its default"
  t_eq "" "$ZTUI_TIMEOUT" "no options leaves the timeout empty"

  ztui_router_parse --title 2>/dev/null
  st=$?
  t_status 1 $st "a valued option with no argument fails parsing"
}

_t_cp_parse_flags() {
  emulate -L zsh
  setopt localoptions
  ztui_router_parse --scroll --cancel-button --default-no --password
  t_true "has_flag sees --scroll" _ztui_has_flag --scroll
  t_true "has_flag sees --cancel-button" _ztui_has_flag --cancel-button
  t_true "has_flag sees --default-no" _ztui_has_flag --default-no
  t_true "has_flag sees --password" _ztui_has_flag --password
  t_false "has_flag rejects an absent flag" _ztui_has_flag --help
  ztui_router_parse --help
  t_true "has_flag sees --help" _ztui_has_flag --help
  t_eq "fallback" "$(_ztui_opt --missing-opt fallback)" "_ztui_opt returns the default for a missing option"
  t_eq "" "$(_ztui_opt --missing-opt)" "_ztui_opt returns empty for a missing option with no default"
}

_t_cp_parse_positionals() {
  emulate -L zsh
  setopt localoptions
  local st
  ztui_router_parse -- echo hi
  t_eq "echo hi" "${ZTUI_ARGS[*]}" "a -- separator is dropped and the rest become positionals"
  ztui_router_parse --bogus-opt foo
  st=$?
  t_status 0 $st "an unknown option does not fail parsing itself (it is left positional)"
  t_eq "--bogus-opt foo" "${ZTUI_ARGS[*]}" "an unknown option is left in the positionals"
  _ztui_check_unknown_opts "${ZTUI_ARGS[@]}" >/dev/null 2>&1
  st=$?
  t_status 2 $st "_ztui_check_unknown_opts rejects a positional that looks like an option"
  ztui_router_parse plain1 --title T plain2
  t_eq "plain1 plain2" "${ZTUI_ARGS[*]}" "positionals around an option are kept in order"
  t_eq "T" "$ZTUI_TITLE" "an option between positionals is still parsed"
}

_t_cp_parse_valued_plus_flag_bug() {
  emulate -L zsh
  setopt localoptions
  # KNOWN BUG (src/cli/router.zsh:52): the copy loop
  # `for k v in ${(kv)_opts}` misaligns when zparseopts stores a bare
  # flag with an empty value in _opts. Which valued option loses its
  # value depends on the assoc hash order, so only some combinations
  # fail — the two marked BUG below fail deterministically (verified
  # across repeated runs); the other three currently pass and are kept
  # as regression coverage for those combinations. See the Agent E
  # report for the exact reproduction.
  ztui_router_parse --title "My Title" --scroll
  t_eq "My Title" "$ZTUI_TITLE" "--title keeps its value when --scroll is also given"
  ztui_router_parse --title "My Title" --cancel-button
  t_eq "My Title" "$ZTUI_TITLE" "BUG: --title keeps its value when --cancel-button is also given"
  ztui_router_parse --timeout 5 --password
  t_eq "5" "$ZTUI_TIMEOUT" "--timeout keeps its value when --password is also given"
  ztui_router_parse --min 2 --max 4 --default-no
  t_eq "2" "${ZTUI_OPTS[--min]}" "--min keeps its value when --default-no is also given"
  t_eq "4" "${ZTUI_OPTS[--max]}" "BUG: --max keeps its value when --default-no is also given"
}

_t_cp_main_help_version() {
  emulate -L zsh
  setopt localoptions
  local st out
  st=$(_cp_run_main)
  t_status 2 $st "ztui_main with no arguments exits 2"
  out=$(<"$ZTUI_TEST_TMP/cli-main.out")
  t_contains "$out" "ztui" "no-args output mentions ztui"
  t_contains "$out" "confirm" "no-args output lists the confirm mode"

  st=$(_cp_run_main --help)
  t_status 2 $st "--help exits 2"
  out=$(<"$ZTUI_TEST_TMP/cli-main.out")
  t_contains "$out" "ztui" "--help output mentions ztui"

  st=$(_cp_run_main --help confirm)
  t_status 2 $st "--help <mode> exits 2"
  out=$(<"$ZTUI_TEST_TMP/cli-main.out")
  t_contains "$out" "confirm" "--help confirm documents confirm"
  t_contains "$out" "Yes" "--help confirm mentions the Yes button"

  st=$(_cp_run_main confirm --help)
  t_status 2 $st "confirm --help exits 2"
  out=$(<"$ZTUI_TEST_TMP/cli-main.out")
  t_contains "$out" "confirm" "confirm --help documents confirm"

  st=$(_cp_run_main --version)
  t_status 0 $st "--version exits 0"
  out=$(<"$ZTUI_TEST_TMP/cli-main.out")
  t_contains "$out" "0.1.0" "--version prints the version number"
  t_contains "$out" "CHAD-ZUI" "--version names the framework"

  st=$(_cp_run_main -V)
  t_status 0 $st "-V is the short form of --version"

  st=$(_cp_run_main bogusmode)
  t_status 2 $st "an unknown mode exits 2"
  out=$(<"$ZTUI_TEST_TMP/cli-main.out")
  t_contains "$out" "unknown mode" "an unknown mode is reported"

  st=$(_cp_run_main --bogus)
  t_status 2 $st "an unknown global option exits 2"
}

_t_cp_mode_handlers_no_curses() {
  emulate -L zsh
  setopt localoptions
  local st
  # These handlers are called directly (not through ztui_main) so no
  # stdin pipe is ever consumed: ztui_main would call ztui_pipe_read
  # for choose/tree and could block on an idle stdin.
  ZTUI_PIPE_ITEMS=()
  _ztui_mode_choose >/dev/null 2>&1
  st=$?
  t_status 2 $st "choose with no items exits 2"
  _ztui_mode_form >/dev/null 2>&1
  st=$?
  t_status 2 $st "form with no field specs exits 2"
  _ztui_mode_run >/dev/null 2>&1
  st=$?
  t_status 2 $st "run with no file exits 2"
  _ztui_mode_lint >/dev/null 2>&1
  st=$?
  t_status 2 $st "lint with no file exits 2"
  _ztui_mode_run /tmp/ztui-tests-no-such-file.ztui >/dev/null 2>&1
  st=$?
  t_status 1 $st "run on a missing file exits 1"
  _ztui_mode_lint /tmp/ztui-tests-no-such-file.ztui >/dev/null 2>&1
  st=$?
  t_status 1 $st "lint on a missing file exits 1"
  _ztui_mode_spin >/dev/null 2>&1
  st=$?
  t_status 2 $st "spin with no command exits 2"
  # NOTE: _ztui_mode_tree has no empty-items check (unlike choose), so
  # calling it with no items would attach /dev/tty and run the event
  # loop in this process — it is deliberately NOT called here. The
  # pure argument translation is tested instead:
  t_eq "0|1|a"$'\n'"1|1|b"$'\n'"2|1|c" "$(_ztui_translate_tree_node "a/b/c")" "tree translates a path spec into depth-labelled nodes"
  t_eq "2|0|leaf" "$(_ztui_translate_tree_node "2|0|leaf")" "tree passes a |-spec through unchanged"
  t_eq "name|input|Your name|value||||" "$(_ztui_translate_form_spec "name=input:Your name:value")" "form translates a shorthand field spec"
  _ztui_translate_form_spec "bad spec" >/dev/null 2>&1
  st=$?
  t_status 1 $st "form rejects a malformed field spec"
}

_t_cp_pipe() {
  emulate -L zsh
  setopt localoptions
  local pipefile=$ZTUI_TEST_TMP/pipe-items.txt
  print -l "sda 931G" "sdb 465G" "nvme0n1 1T" > $pipefile
  ztui_pipe_read < $pipefile
  t_eq "3" "${#ZTUI_PIPE_ITEMS}" "pipe_read reads one item per line"
  t_eq "sda 931G" "${ZTUI_PIPE_ITEMS[1]}" "pipe_read keeps the first line whole"
  t_eq "nvme0n1 1T" "${ZTUI_PIPE_ITEMS[3]}" "pipe_read keeps the last line whole"

  ztui_pipe_read_columns 1 < $pipefile
  t_eq "sda sdb nvme0n1" "${ZTUI_PIPE_ITEMS[*]}" "pipe_read_columns keeps column 1"
  ztui_pipe_read_columns 2 < $pipefile
  t_eq "931G 465G 1T" "${ZTUI_PIPE_ITEMS[*]}" "pipe_read_columns keeps column 2"
  ztui_pipe_read_columns 3 < $pipefile
  t_eq "0" "${#ZTUI_PIPE_ITEMS}" "pipe_read_columns drops lines with no such column"
  ztui_pipe_read_columns 0 < $pipefile
  t_eq "3" "${#ZTUI_PIPE_ITEMS}" "pipe_read_columns 0 keeps whole lines"

  print -l "a,b,c" "d,e,f" > $pipefile
  ZTUI_PIPE_DELIM=","
  ztui_pipe_read_columns 2 < $pipefile
  t_eq "b e" "${ZTUI_PIPE_ITEMS[*]}" "pipe_read_columns honours a custom delimiter"
  ZTUI_PIPE_DELIM=

  print -n "" > $pipefile
  ztui_pipe_read < $pipefile
  t_eq "0" "${#ZTUI_PIPE_ITEMS}" "pipe_read on an empty input yields no items"

  # A redirected stdin is not a tty, so pipe input is detected.
  t_true "pipe_has_input is true for a redirected stdin" ztui_pipe_has_input < $pipefile
}

_t_cp_plugin_gap() {
  emulate -L zsh
  setopt localoptions
  local st
  # Plugin dispatch: the router consults ZTUI_PLUGIN_COMMANDS (and loads
  # plugins once) before reporting an unknown mode. Formerly a known gap
  # (Agent D report); fixed in the router's dispatch, so this now pins
  # the working behaviour.
  _ztui_cp_plugin_demo() {
    emulate -L zsh
    setopt localoptions
    # _cp_run_main runs ztui_main inside $(...) (a subshell), so a
    # global set here would never reach the parent — leave a marker
    # file instead.
    print -r -- "called" > "$ZTUI_TEST_TMP/plugin-called"
    return 0
  }
  rm -f "$ZTUI_TEST_TMP/plugin-called"
  ztui_plugin_register_command demo _ztui_cp_plugin_demo
  st=$?
  t_status 0 $st "registering a plugin command succeeds"
  t_eq "_ztui_cp_plugin_demo" "$(ztui_plugin_command_fn demo)" "the registered command resolves to its function"
  st=$(_cp_run_main demo)
  t_status 0 $st "a registered plugin command dispatches (exit 0)"
  t_true "the plugin command function is called" test -f "$ZTUI_TEST_TMP/plugin-called"
}

_t_cp_parse_valued
_t_cp_parse_flags
_t_cp_parse_positionals
_t_cp_parse_valued_plus_flag_bug
_t_cp_main_help_version
_t_cp_mode_handlers_no_curses
_t_cp_pipe
_t_cp_plugin_gap
