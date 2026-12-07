# src/dsl/parser.zsh — Recursive-descent parser for .ztui files (pure Zsh)
emulate -L zsh
setopt localoptions

# AST lives in the global assoc ZTUI_DSL_AST. Layout:
#   screen_count / set_count / plugin_count / include_count
#   screen:<n>:name  screen:<n>:line  screen:<n>:widget_count
#   screen:<n>:widget:<m>:type  :label  :line  :prop_count
#   screen:<n>:widget:<m>:prop:<k>:key  :value  :kind  :line
#     kind is one of string|number|bool|ident|list; list values join
#     items with $'\x1f' and also record :count on the prop key.
#   set:<n>:key  :value  :kind  :line
#   plugin:<n>:name  :line  :prop_count  :prop:<k>:key  :value  :kind  :line
#   include:<n>:file  :line
# Parse errors are collected in ZTUI_DSL_ERRORS ("line: message").
# ztui_dsl_parse returns 0 on a clean parse, 1 on any error.
# Depends on src/dsl/lexer.zsh (sourced automatically when possible).

typeset -g -A ZTUI_DSL_AST
typeset -g -i ZTUI_DSL_POS=1
typeset -g _ZTUI_DSL_VALUE='' _ZTUI_DSL_VALUE_KIND='' _ZTUI_DSL_VALUE_LINE=0

# _ztui_dsl_ensure_lexer — source lexer.zsh if ztui_dsl_tokenize is missing.
_ztui_dsl_ensure_lexer() {
  emulate -L zsh
  setopt localoptions
  (( $+functions[ztui_dsl_tokenize] )) && return 0
  local here=${(%):-%x}
  local dir=${here:h}
  if [[ -r $dir/lexer.zsh ]]; then
    source "$dir/lexer.zsh"
  elif [[ -n $ZTUI_ROOT && -r $ZTUI_ROOT/src/dsl/lexer.zsh ]]; then
    source "$ZTUI_ROOT/src/dsl/lexer.zsh"
  else
    print -u2 -- "ztui: parser needs src/dsl/lexer.zsh (set ZTUI_ROOT or source it first)"
    return 1
  fi
  (( $+functions[ztui_dsl_tokenize] ))
}

_ztui_dsl_peek_type() {
  emulate -L zsh
  setopt localoptions
  local tok=${ZTUI_DSL_TOKENS[$ZTUI_DSL_POS]:-eof:}
  print -r -- "${tok%%:*}"
}

_ztui_dsl_peek_value() {
  emulate -L zsh
  setopt localoptions
  local tok=${ZTUI_DSL_TOKENS[$ZTUI_DSL_POS]:-eof:}
  print -r -- "${tok#*:}"
}

_ztui_dsl_peek_line() {
  emulate -L zsh
  setopt localoptions
  print -r -- "${ZTUI_DSL_TOKEN_LINES[$ZTUI_DSL_POS]:-0}"
}

_ztui_dsl_next() {
  emulate -L zsh
  setopt localoptions
  (( ZTUI_DSL_POS++ ))
}

_ztui_dsl_error() {
  emulate -L zsh
  setopt localoptions
  ZTUI_DSL_ERRORS+=( "$1: $2" )
}

# _ztui_dsl_expect <type> <what> — consume a token of the given type or
# record an error and return 1. The consumed value is left in
# _ZTUI_DSL_VALUE (unescaped for strings).
_ztui_dsl_expect() {
  emulate -L zsh
  setopt localoptions
  local want=$1 what=$2
  local got=$(_ztui_dsl_peek_type) line=$(_ztui_dsl_peek_line)
  if [[ $got != $want ]]; then
    _ztui_dsl_error "$line" "expected $what but found '${got}'"
    return 1
  fi
  local raw=$(_ztui_dsl_peek_value)
  if [[ $want == string ]]; then
    _ZTUI_DSL_VALUE=$(_ztui_dsl_unescape "$raw")
  else
    _ZTUI_DSL_VALUE=$raw
  fi
  _ZTUI_DSL_VALUE_LINE=$line
  _ztui_dsl_next
  return 0
}

# _ztui_dsl_parse_value — parse one value at the cursor into
# _ZTUI_DSL_VALUE / _ZTUI_DSL_VALUE_KIND. Returns 0 on success.
_ztui_dsl_parse_value() {
  emulate -L zsh
  setopt localoptions
  local t=$(_ztui_dsl_peek_type) line=$(_ztui_dsl_peek_line)
  case $t in
    string)
      _ztui_dsl_expect string 'a string value' || return 1
      _ZTUI_DSL_VALUE_KIND=string
      ;;
    number)
      _ztui_dsl_expect number 'a number value' || return 1
      _ZTUI_DSL_VALUE_KIND=number
      ;;
    bool)
      _ztui_dsl_expect bool 'a boolean value' || return 1
      _ZTUI_DSL_VALUE_KIND=bool
      ;;
    ident)
      _ztui_dsl_expect ident 'a value' || return 1
      _ZTUI_DSL_VALUE_KIND=ident
      ;;
    lbracket)
      _ztui_dsl_next
      local -a items=()
      items=()
      if [[ $(_ztui_dsl_peek_type) == rbracket ]]; then
        _ztui_dsl_next
      else
        while true; do
          _ztui_dsl_parse_value || return 1
          items+=( "$_ZTUI_DSL_VALUE" )
          case $(_ztui_dsl_peek_type) in
            comma) _ztui_dsl_next ;;
            rbracket) _ztui_dsl_next; break ;;
            *) _ztui_dsl_error "$(_ztui_dsl_peek_line)" "expected ',' or ']' in list"; return 1 ;;
          esac
        done
      fi
      local joined='' item='' first=1
      for item in "${items[@]}"; do
        if (( first )); then first=0; else joined+=$'\x1f'; fi
        joined+="$item"
      done
      _ZTUI_DSL_VALUE=$joined
      _ZTUI_DSL_VALUE_KIND=list
      ;;
    *)
      _ztui_dsl_error "$line" "expected a value but found '${t}'"
      return 1
      ;;
  esac
  return 0
}

# _ztui_dsl_parse_props <prefix> — parse "key = value" lines into
# <prefix>:prop_count / :prop:<k>:key|:value|:kind|:line. Stops at '}'.
# Returns 0 on success, 1 if any prop failed to parse.
_ztui_dsl_parse_props() {
  emulate -L zsh
  setopt localoptions
  local prefix=$1
  local -i count=0 bad=0
  while true; do
    case $(_ztui_dsl_peek_type) in
      rbrace|eof) break ;;
      semicolon) _ztui_dsl_next; continue ;;
      ident)
        local key=$(_ztui_dsl_peek_value) kline=$(_ztui_dsl_peek_line)
        _ztui_dsl_next
        if ! _ztui_dsl_expect equal "'=' after property '$key'"; then bad=1; break; fi
        if ! _ztui_dsl_parse_value; then bad=1; break; fi
        (( count++ ))
        ZTUI_DSL_AST[${prefix}:prop_count]=$count
        ZTUI_DSL_AST[${prefix}:prop:${count}:key]=$key
        ZTUI_DSL_AST[${prefix}:prop:${count}:value]=$_ZTUI_DSL_VALUE
        ZTUI_DSL_AST[${prefix}:prop:${count}:kind]=$_ZTUI_DSL_VALUE_KIND
        ZTUI_DSL_AST[${prefix}:prop:${count}:line]=$kline
        [[ $(_ztui_dsl_peek_type) == semicolon ]] && _ztui_dsl_next
        ;;
      *)
        _ztui_dsl_error "$(_ztui_dsl_peek_line)" "expected a property (key = value) but found '$(_ztui_dsl_peek_type)'"
        bad=1
        break
        ;;
    esac
  done
  return $bad
}

# _ztui_dsl_sync — skip tokens until a '}' , ';' or end of file is reached.
_ztui_dsl_sync() {
  emulate -L zsh
  setopt localoptions
  while true; do
    case $(_ztui_dsl_peek_type) in
      rbrace|semicolon|eof) return 0 ;;
      *) _ztui_dsl_next ;;
    esac
  done
}

# _ztui_dsl_parse_screen — cursor is on 'screen'.
_ztui_dsl_parse_screen() {
  emulate -L zsh
  setopt localoptions
  local -i n=$(( ${ZTUI_DSL_AST[screen_count]:-0} + 1 ))
  local line=$(_ztui_dsl_peek_line)
  _ztui_dsl_next
  if ! _ztui_dsl_expect string 'a screen name string after screen'; then
    _ztui_dsl_sync; return 1
  fi
  local name=$_ZTUI_DSL_VALUE
  if ! _ztui_dsl_expect lbrace "'{' after screen name"; then
    _ztui_dsl_sync; return 1
  fi
  ZTUI_DSL_AST[screen_count]=$n
  ZTUI_DSL_AST[screen:${n}:name]=$name
  ZTUI_DSL_AST[screen:${n}:line]=$line
  ZTUI_DSL_AST[screen:${n}:widget_count]=0
  local -i w=0 bad=0
  while true; do
    case $(_ztui_dsl_peek_type) in
      rbrace) _ztui_dsl_next; break ;;
      eof)
        _ztui_dsl_error "$line" "screen '$name' is missing its closing '}'"
        return 1
        ;;
      semicolon) _ztui_dsl_next; continue ;;
      ident)
        local wtype=$(_ztui_dsl_peek_value) wline=$(_ztui_dsl_peek_line)
        _ztui_dsl_next
        local label=''
        if [[ $(_ztui_dsl_peek_type) == string ]]; then
          _ztui_dsl_expect string 'a widget label string' || { bad=1; _ztui_dsl_sync; continue; }
          label=$_ZTUI_DSL_VALUE
        fi
        if ! _ztui_dsl_expect lbrace "'{' after widget '$wtype'"; then
          bad=1; _ztui_dsl_sync; continue
        fi
        (( w++ ))
        local wprefix="screen:${n}:widget:$w"
        ZTUI_DSL_AST[screen:${n}:widget_count]=$w
        ZTUI_DSL_AST[${wprefix}:type]=$wtype
        ZTUI_DSL_AST[${wprefix}:label]=$label
        ZTUI_DSL_AST[${wprefix}:line]=$wline
        ZTUI_DSL_AST[${wprefix}:prop_count]=0
        if ! _ztui_dsl_parse_props "$wprefix"; then bad=1; fi
        if [[ $(_ztui_dsl_peek_type) == rbrace ]]; then
          _ztui_dsl_next
        else
          _ztui_dsl_error "$(_ztui_dsl_peek_line)" "widget '$wtype' is missing its closing '}'"
          bad=1
          _ztui_dsl_sync
          [[ $(_ztui_dsl_peek_type) == rbrace ]] && _ztui_dsl_next
        fi
        [[ $(_ztui_dsl_peek_type) == semicolon ]] && _ztui_dsl_next
        ;;
      *)
        _ztui_dsl_error "$(_ztui_dsl_peek_line)" "expected a widget type but found '$(_ztui_dsl_peek_type)'"
        bad=1
        _ztui_dsl_sync
        [[ $(_ztui_dsl_peek_type) == rbrace ]] && _ztui_dsl_next
        break
        ;;
    esac
  done
  return $bad
}

# _ztui_dsl_parse_plugin — cursor is on 'plugin'.
_ztui_dsl_parse_plugin() {
  emulate -L zsh
  setopt localoptions
  local -i n=$(( ${ZTUI_DSL_AST[plugin_count]:-0} + 1 ))
  local line=$(_ztui_dsl_peek_line)
  _ztui_dsl_next
  if ! _ztui_dsl_expect string 'a plugin name string after plugin'; then
    _ztui_dsl_sync; return 1
  fi
  local name=$_ZTUI_DSL_VALUE
  if ! _ztui_dsl_expect lbrace "'{' after plugin name"; then
    _ztui_dsl_sync; return 1
  fi
  ZTUI_DSL_AST[plugin_count]=$n
  ZTUI_DSL_AST[plugin:${n}:name]=$name
  ZTUI_DSL_AST[plugin:${n}:line]=$line
  ZTUI_DSL_AST[plugin:${n}:prop_count]=0
  local bad=0
  _ztui_dsl_parse_props "plugin:$n" || bad=1
  if [[ $(_ztui_dsl_peek_type) == rbrace ]]; then
    _ztui_dsl_next
  else
    _ztui_dsl_error "$(_ztui_dsl_peek_line)" "plugin '$name' is missing its closing '}'"
    bad=1
    _ztui_dsl_sync
    [[ $(_ztui_dsl_peek_type) == rbrace ]] && _ztui_dsl_next
  fi
  return $bad
}

# ztui_dsl_parse_tokens — parse the tokens already in ZTUI_DSL_TOKENS.
ztui_dsl_parse_tokens() {
  emulate -L zsh
  setopt localoptions
  ZTUI_DSL_AST=()
  ZTUI_DSL_AST[screen_count]=0
  ZTUI_DSL_AST[set_count]=0
  ZTUI_DSL_AST[plugin_count]=0
  ZTUI_DSL_AST[include_count]=0
  ZTUI_DSL_POS=1
  local -i bad=0
  while true; do
    case $(_ztui_dsl_peek_type) in
      eof) break ;;
      semicolon) _ztui_dsl_next; continue ;;
      screen) _ztui_dsl_parse_screen || bad=1 ;;
      plugin) _ztui_dsl_parse_plugin || bad=1 ;;
      set)
        local line=$(_ztui_dsl_peek_line)
        _ztui_dsl_next
        if [[ $(_ztui_dsl_peek_type) != ident ]]; then
          _ztui_dsl_error "$line" "expected a variable name after 'set'"
          bad=1; _ztui_dsl_sync; continue
        fi
        local key=$(_ztui_dsl_peek_value)
        _ztui_dsl_next
        if ! _ztui_dsl_expect equal "'=' after 'set $key'"; then
          bad=1; _ztui_dsl_sync; continue
        fi
        if ! _ztui_dsl_parse_value; then
          bad=1; _ztui_dsl_sync; continue
        fi
        local -i n=$(( ${ZTUI_DSL_AST[set_count]:-0} + 1 ))
        ZTUI_DSL_AST[set_count]=$n
        ZTUI_DSL_AST[set:${n}:key]=$key
        ZTUI_DSL_AST[set:${n}:value]=$_ZTUI_DSL_VALUE
        ZTUI_DSL_AST[set:${n}:kind]=$_ZTUI_DSL_VALUE_KIND
        ZTUI_DSL_AST[set:${n}:line]=$line
        [[ $(_ztui_dsl_peek_type) == semicolon ]] && _ztui_dsl_next
        ;;
      include)
        local line=$(_ztui_dsl_peek_line)
        _ztui_dsl_next
        if ! _ztui_dsl_expect string 'a file path string after include'; then
          bad=1; _ztui_dsl_sync; continue
        fi
        local -i n=$(( ${ZTUI_DSL_AST[include_count]:-0} + 1 ))
        ZTUI_DSL_AST[include_count]=$n
        ZTUI_DSL_AST[include:${n}:file]=$_ZTUI_DSL_VALUE
        ZTUI_DSL_AST[include:${n}:line]=$line
        [[ $(_ztui_dsl_peek_type) == semicolon ]] && _ztui_dsl_next
        ;;
      *)
        _ztui_dsl_error "$(_ztui_dsl_peek_line)" "unexpected top-level token '$(_ztui_dsl_peek_type)' (expected screen, set, plugin or include)"
        bad=1
        _ztui_dsl_next
        ;;
    esac
  done
  (( ${#ZTUI_DSL_ERRORS} == 0 && bad == 0 ))
}

# ztui_dsl_parse <file> — tokenize then parse a .ztui file.
# A lex error does not stop parsing: the token stream is still parsed
# so the caller gets every error, not just the first one.
ztui_dsl_parse() {
  emulate -L zsh
  setopt localoptions
  _ztui_dsl_ensure_lexer || return 1
  ZTUI_DSL_ERRORS=()
  ztui_dsl_tokenize "$1"
  local -i tok_rc=$?
  ztui_dsl_parse_tokens
  local -i parse_rc=$?
  (( tok_rc == 0 && parse_rc == 0 ))
}

# ztui_dsl_ast_get <key> — print one AST value (empty when absent).
ztui_dsl_ast_get() {
  emulate -L zsh
  setopt localoptions
  print -r -- "${ZTUI_DSL_AST[$1]:-}"
}

# ztui_dsl_widget_prop <screen-index> <widget-index> <key> — print a
# widget property value, or nothing when the property is absent.
ztui_dsl_widget_prop() {
  emulate -L zsh
  setopt localoptions
  local -i s=$1 w=$2
  local -i k=0 count=${ZTUI_DSL_AST[screen:${s}:widget:${w}:prop_count]:-0}
  for (( k = 1; k <= count; k++ )); do
    if [[ ${ZTUI_DSL_AST[screen:${s}:widget:${w}:prop:${k}:key]} == $3 ]]; then
      print -r -- "${ZTUI_DSL_AST[screen:${s}:widget:${w}:prop:${k}:value]}"
      return 0
    fi
  done
  return 1
}

# ztui_dsl_screen_index <name> — print the 1-based index of a screen,
# or return 1 when no screen has that name.
ztui_dsl_screen_index() {
  emulate -L zsh
  setopt localoptions
  local -i i=0 count=${ZTUI_DSL_AST[screen_count]:-0}
  for (( i = 1; i <= count; i++ )); do
    if [[ ${ZTUI_DSL_AST[screen:${i}:name]} == $1 ]]; then
      print -r -- "$i"
      return 0
    fi
  done
  return 1
}
