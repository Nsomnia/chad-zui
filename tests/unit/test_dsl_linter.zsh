# tests/unit/test_dsl_linter.zsh — Unit tests for src/dsl/lexer.zsh, parser.zsh and linter.zsh.
emulate -L zsh
setopt localoptions

source "${${(%):-%x}:h:h}/test_helpers.zsh"

# Fixture directory for this file.
_dsl_fix() {
  emulate -L zsh
  setopt localoptions
  print -r -- "$ZTUI_TEST_ROOT/tests/unit/fixtures/$1"
}

# _dsl_lint <file> — run ztui_dsl_lint capturing its output to
# $ZTUI_TEST_TMP/dsl-lint.out and print the exit status.
_dsl_lint() {
  emulate -L zsh
  setopt localoptions
  ztui_dsl_lint "$1" >"$ZTUI_TEST_TMP/dsl-lint.out" 2>&1
  print -r -- $?
}

_t_dsl_lexer() {
  emulate -L zsh
  setopt localoptions
  local st
  ztui_dsl_tokenize_text 'screen "S" { msgbox "Hi" { text = "x" } }'
  st=$?
  t_status 0 $st "tokenizing a well-formed line returns 0"
  t_eq "screen:screen" "${ZTUI_DSL_TOKENS[1]}" "first token is the screen keyword"
  t_eq "string:S" "${ZTUI_DSL_TOKENS[2]}" "screen name becomes a string token"
  t_eq "lbrace:{" "${ZTUI_DSL_TOKENS[3]}" "an opening brace becomes an lbrace token"
  t_eq "ident:msgbox" "${ZTUI_DSL_TOKENS[4]}" "a widget type becomes an ident token"
  t_eq "eof:" "${ZTUI_DSL_TOKENS[-1]}" "the token stream ends with eof"
  t_eq "1" "${ZTUI_DSL_TOKEN_LINES[1]}" "token line numbers are recorded"
  t_eq "string" "$(ztui_dsl_token_type 2)" "token_type reports a token's type"
  t_eq "S" "$(ztui_dsl_token_value 2)" "token_value reports a token's value"
  t_eq "1" "$(ztui_dsl_token_line 2)" "token_line reports a token's line"

  ztui_dsl_tokenize_text 'set n = 42
set b = true
set f = 1.5'
  t_eq "number:42" "${ZTUI_DSL_TOKENS[4]}" "an integer becomes a number token"
  t_eq "bool:true" "${ZTUI_DSL_TOKENS[8]}" "true becomes a bool token"
  t_eq "number:1.5" "${ZTUI_DSL_TOKENS[12]}" "a decimal becomes a number token"

  ztui_dsl_tokenize_text '# only a comment
screen "S" {}'
  t_status 0 $? "a leading comment line tokenizes cleanly"
  t_eq "screen:screen" "${ZTUI_DSL_TOKENS[1]}" "comments produce no tokens"

  ztui_dsl_tokenize_text 'screen "S" { msgbox "Hi" { text = "a\nb\tc\"d\\e" } }'
  t_contains "${ZTUI_DSL_TOKENS[*]}" 'string:a\nb\tc\"d\\e' "string tokens keep their raw escapes (unescaping is the parser's job)"

  ztui_dsl_tokenize_text 'set items = ["a", "b"]'
  t_contains "${ZTUI_DSL_TOKENS[*]}" "lbracket:[" "a list opens with lbracket"
  t_contains "${ZTUI_DSL_TOKENS[*]}" "comma:," "list items are comma-separated"
  t_contains "${ZTUI_DSL_TOKENS[*]}" "rbracket:]" "a list closes with rbracket"

  ztui_dsl_tokenize_text 'screen "S" { msgbox "Hi" { text = "unterminated } }'
  st=$?
  t_status 1 $st "an unterminated string fails tokenization"
  t_contains "${ZTUI_DSL_ERRORS[*]}" "unexpected character" "an unterminated string is reported as a lex error"

  ztui_dsl_tokenize /tmp/ztui-tests-no-such-file.ztui 2>/dev/null
  st=$?
  t_status 1 $st "tokenizing a missing file returns 1"
  t_contains "${ZTUI_DSL_ERRORS[*]}" "cannot read" "a missing file is reported as unreadable"
  t_eq "" "$(ztui_dsl_token_type 1)" "token_type on an empty stream prints nothing"
}

_t_dsl_parser() {
  emulate -L zsh
  setopt localoptions
  local st
  ztui_dsl_parse "$(_dsl_fix valid_minimal.ztui)"
  st=$?
  t_status 0 $st "parsing the minimal valid file returns 0"
  t_eq "1" "$(ztui_dsl_ast_get screen_count)" "AST records one screen"
  t_eq "Only" "$(ztui_dsl_ast_get screen:1:name)" "AST records the screen name"
  t_eq "1" "$(ztui_dsl_ast_get screen:1:widget_count)" "AST records one widget"
  t_eq "msgbox" "$(ztui_dsl_ast_get screen:1:widget:1:type)" "AST records the widget type"
  t_eq "Hello" "$(ztui_dsl_ast_get screen:1:widget:1:label)" "AST records the widget label"
  t_eq "Hi." "$(ztui_dsl_widget_prop 1 1 text)" "widget_prop finds a string property"
  t_eq "string" "$(ztui_dsl_ast_get screen:1:widget:1:prop:1:kind)" "AST records the property kind"
  t_eq "0" "$(ztui_dsl_ast_get set_count)" "AST records zero set declarations"
  t_eq "1" "$(ztui_dsl_screen_index Only)" "screen_index finds a screen by name"
  ztui_dsl_screen_index Nope 2>/dev/null
  st=$?
  t_status 1 $st "screen_index returns 1 for an unknown screen"
  ztui_dsl_widget_prop 1 1 nosuchprop 2>/dev/null
  st=$?
  t_status 1 $st "widget_prop returns 1 for a missing property"

  ztui_dsl_parse "$(_dsl_fix valid.ztui)"
  st=$?
  t_status 0 $st "parsing the full valid fixture returns 0"
  t_eq "6" "$(ztui_dsl_ast_get screen_count)" "the full fixture has six screens"
  t_eq "2" "$(ztui_dsl_ast_get set_count)" "the full fixture has two set declarations"
  t_eq "dialog_classic" "$(ztui_dsl_ast_get set:1:value)" "the theme set value is recorded"
  t_eq "2" "$(ztui_dsl_screen_index Pick)" "screen_index counts in file order"
  t_eq "red"$'\x1f'"green"$'\x1f'"blue" "$(ztui_dsl_widget_prop 2 1 items)" "list values join with the unit separator"
  t_eq "5" "$(ztui_dsl_ast_get screen:2:widget:2:prop_count)" "numselect records its properties (min, max, step, value, var)"

  ztui_dsl_parse "$(_dsl_fix invalid_syntax.ztui)"
  st=$?
  t_status 1 $st "parsing a file with a missing brace returns 1"
  if (( ${#ZTUI_DSL_ERRORS} > 0 )); then
    t_ok "parse errors are collected"
  else
    t_fail "parse errors are collected" "ZTUI_DSL_ERRORS is empty after a failed parse"
  fi
  ztui_dsl_parse /tmp/ztui-tests-no-such-file.ztui 2>/dev/null
  st=$?
  t_status 1 $st "parsing a missing file returns 1"
}

_t_dsl_lint_valid() {
  emulate -L zsh
  setopt localoptions
  local st out
  st=$(_dsl_lint "$(_dsl_fix valid.ztui)")
  t_status 0 $st "lint on the full valid fixture returns 0"
  out=$(<"$ZTUI_TEST_TMP/dsl-lint.out")
  t_eq "" "$out" "lint on the full valid fixture prints nothing"
  st=$(_dsl_lint "$(_dsl_fix valid_minimal.ztui)")
  t_status 0 $st "lint on the minimal valid fixture returns 0"
}

_t_dsl_lint_invalid() {
  emulate -L zsh
  setopt localoptions
  local st out
  # Each case: fixture, expected status, a substring the output must contain.
  local -a cases
  cases=(
    "invalid_syntax|1|missing its closing"
    "invalid_unknown_widget|1|unknown widget type 'frobnicate'"
    "invalid_unknown_prop|1|unknown property 'frobnicate'"
    "invalid_missing_required|1|missing required property 'text'"
    "invalid_dup_screen|1|duplicate screen name 'Same'"
    "invalid_min_max|1|min (10) greater than max (1)"
    "invalid_bad_regex|1|not a valid regex"
    "invalid_unknown_theme|1|unknown theme 'nope'"
    "invalid_empty_list|1|must not be an empty list"
    "invalid_dangling_next|1|no screen named 'Nope' exists"
    "invalid_char_limit|1|char_limit (0) that must be greater than 0"
    "invalid_dup_prop|1|duplicate property 'text'"
    "invalid_unterminated|1|unexpected character"
  )
  local c name want needle
  for c in "${cases[@]}"; do
    name=${c%%|*}
    want=${c#*|}
    want=${want%%|*}
    needle=${c##*|}
    st=$(_dsl_lint "$(_dsl_fix $name.ztui)")
    t_status "$want" "$st" "lint $name returns $want"
    out=$(<"$ZTUI_TEST_TMP/dsl-lint.out")
    t_contains "$out" "$needle" "lint $name reports: $needle"
  done
  st=$(_dsl_lint /tmp/ztui-tests-no-such-file.ztui)
  t_status 2 $st "lint on a missing file returns 2"
  out=$(<"$ZTUI_TEST_TMP/dsl-lint.out")
  t_contains "$out" "cannot read file" "lint on a missing file says it cannot read it"
}

_t_dsl_lint_known_bugs() {
  emulate -L zsh
  setopt localoptions
  local st out
  # KNOWN BUG (src/dsl/lexer.zsh): the number regex has no `-?`, so a
  # negative number is a lex error — but DSL_SPECIFICATION.md §2 says
  # numbers are `-?[0-9]+(\.[0-9]+)?`, and the linter's own
  # _ztui_dsl_lint_is_number accepts `-?`. This asserts the correct
  # behaviour and currently FAILS.
  st=$(_dsl_lint "$(_dsl_fix invalid_negative.ztui)")
  t_status 0 $st "BUG: lint accepts a negative number (min = -3)"
  # KNOWN BUG (src/dsl/lexer.zsh): the ident regex has no `-`, so a
  # hyphenated ident is a lex error — but the spec says idents are
  # `[A-Za-z_][A-Za-z0-9_-]*`. Correct behaviour: the file parses and
  # the linter flags `my-prop` as an unknown property.
  st=$(_dsl_lint "$(_dsl_fix invalid_hyphen_ident.ztui)")
  t_status 1 $st "BUG: lint on a hyphenated property still returns 1 (as unknown property)"
  out=$(<"$ZTUI_TEST_TMP/dsl-lint.out")
  t_contains "$out" "unknown property 'my-prop'" "BUG: a hyphenated property is reported as unknown, not a lex error"
  t_not_contains "$out" "unexpected character" "BUG: no lex error for a hyphenated ident"
  # KNOWN BUG (src/dsl/lexer.zsh): an unknown escape such as `\q` is
  # silently turned into `q` — but the spec says any `\x` other than
  # \" \\ \n \t is a lex error.
  st=$(_dsl_lint "$(_dsl_fix invalid_bad_escape.ztui)")
  t_status 1 $st "BUG: lint rejects an unknown string escape (\\q)"
}

_t_dsl_lexer
_t_dsl_parser
_t_dsl_lint_valid
_t_dsl_lint_invalid
_t_dsl_lint_known_bugs
