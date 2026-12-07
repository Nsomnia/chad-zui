# src/dsl/lexer.zsh — Tokenizer for the .ztui declarative language (pure Zsh, PCRE)
emulate -L zsh
setopt localoptions

# Token format (global array ZTUI_DSL_TOKENS): one "type:value" entry per token.
#   Types: screen set plugin include ident string number bool lbrace rbrace
#          lbracket rbracket equal comma semicolon eof error
#   A parallel array ZTUI_DSL_TOKEN_LINES holds the 1-based source line of
#   each token. Lex errors are collected in ZTUI_DSL_ERRORS ("line: message").
#   ztui_dsl_tokenize returns 0 when the file was fully tokenized, 1 when
#   it could not be read or any lex error was found.
#   Strings are double-quoted, single-line, with \" \\ \n \t escapes.
#   Comments start with # outside a string and run to end of line.
#   Keywords (screen/set/plugin/include) are emitted as their own token
#   types; true/false become bool tokens.

typeset -g -a ZTUI_DSL_TOKENS ZTUI_DSL_TOKEN_LINES ZTUI_DSL_ERRORS

# _ztui_dsl_unescape <raw> — print a string token's inner text with escapes resolved.
_ztui_dsl_unescape() {
  emulate -L zsh
  setopt localoptions
  local raw=${1:-} out='' i=1 c n
  while (( i <= ${#raw} )); do
    c=${raw[$i]}
    if [[ $c == '\' ]]; then
      (( i++ ))
      n=${raw[$i]}
      case $n in
        n) out+=$'\n' ;;
        t) out+=$'\t' ;;
        r) out+=$'\r' ;;
        '"' ) out+='"' ;;
        '\') out+='\' ;;
        *) out+="$n" ;;
      esac
    else
      out+="$c"
    fi
    (( i++ ))
  done
  print -r -- "$out"
}

# _ztui_dsl_add_token <type> <value> <line>
_ztui_dsl_add_token() {
  emulate -L zsh
  setopt localoptions
  ZTUI_DSL_TOKENS+=( "$1:$2" )
  ZTUI_DSL_TOKEN_LINES+=( "$3" )
}

# ztui_dsl_tokenize_text <text> — tokenize literal text (lines split on \n).
# Resets ZTUI_DSL_TOKENS / ZTUI_DSL_TOKEN_LINES / ZTUI_DSL_ERRORS.
ztui_dsl_tokenize_text() {
  emulate -L zsh
  setopt localoptions
  zmodload zsh/pcre 2>/dev/null
  local text=${1:-}
  local -a lines=()
  ZTUI_DSL_TOKENS=()
  ZTUI_DSL_TOKEN_LINES=()
  ZTUI_DSL_ERRORS=()
  lines=( "${(@f)text}" )
  # A trailing newline produces no extra empty line in (@f); an empty
  # file produces one empty element — both are harmless here.
  local lineno=0 line='' rest='' len=0 pos=1 ch=''
  # Escape-scan state for string tokens. Declared ONCE here, never with
  # a bare `local` inside the loop: in zsh, re-declaring an existing
  # local without an assignment PRINTS its current value to stdout,
  # which used to leak `c2=<last char>` / `n2=''` per string token.
  local inner='' j=1 c2='' n2='' ok=1
  for line in "${lines[@]}"; do
    (( lineno++ ))
    line=${line%$'\r'}
    len=${#line}
    pos=1
    while (( pos <= len )); do
      ch=${line[$pos]}
      case $ch in
        ' '|$'\t') (( pos++ )); continue ;;
        '#') break ;;
      esac
      rest=${line[$pos,-1]}
      if [[ $rest =~ '^"(([^"\\]|\\.)*)"' ]]; then
        # Strings allow only \" \\ \n \t escapes (spec §2). Any other
        # \x is a lex error, not a silent pass-through.
        inner=${match[1]}; j=1; c2=''; n2=''; ok=1
        while (( j <= ${#inner} )); do
          c2=${inner[$j]}
          if [[ $c2 == '\' ]]; then
            (( j++ ))
            n2=${inner[$j]}
            case $n2 in
              '"'|'\'|n|t) ;;
              *)
                ok=0
                _ztui_dsl_add_token error "\\$n2" "$lineno"
                ZTUI_DSL_ERRORS+=( "$lineno: invalid escape '\\$n2'" )
                break
                ;;
            esac
          fi
          (( j++ ))
        done
        (( ok )) && _ztui_dsl_add_token string "$inner" "$lineno"
        (( pos += ${#MATCH} ))
      elif [[ $rest =~ '^(-?[0-9]+(\.[0-9]+)?)' ]]; then
        _ztui_dsl_add_token number "${match[1]}" "$lineno"
        (( pos += ${#MATCH} ))
      elif [[ $rest =~ '^([A-Za-z_][A-Za-z0-9_-]*)' ]]; then
        local word=${match[1]}
        case $word in
          screen|set|plugin|include) _ztui_dsl_add_token "$word" "$word" "$lineno" ;;
          true|false) _ztui_dsl_add_token bool "$word" "$lineno" ;;
          *) _ztui_dsl_add_token ident "$word" "$lineno" ;;
        esac
        (( pos += ${#MATCH} ))
      else
        case $ch in
          '{') _ztui_dsl_add_token lbrace '{' "$lineno" ;;
          '}') _ztui_dsl_add_token rbrace '}' "$lineno" ;;
          '[') _ztui_dsl_add_token lbracket '[' "$lineno" ;;
          ']') _ztui_dsl_add_token rbracket ']' "$lineno" ;;
          '=') _ztui_dsl_add_token equal '=' "$lineno" ;;
          ',') _ztui_dsl_add_token comma ',' "$lineno" ;;
          ';') _ztui_dsl_add_token semicolon ';' "$lineno" ;;
          *)
            _ztui_dsl_add_token error "$ch" "$lineno"
            ZTUI_DSL_ERRORS+=( "$lineno: unexpected character '$ch'" )
            ;;
        esac
        (( pos++ ))
      fi
    done
  done
  _ztui_dsl_add_token eof '' "$lineno"
  (( ${#ZTUI_DSL_ERRORS} == 0 ))
}

# ztui_dsl_tokenize <file> — tokenize a .ztui file from disk.
ztui_dsl_tokenize() {
  emulate -L zsh
  setopt localoptions
  zmodload zsh/mapfile 2>/dev/null
  local file=${1:-}
  if [[ -z $file || ! -r $file ]]; then
    ZTUI_DSL_TOKENS=()
    ZTUI_DSL_TOKEN_LINES=()
    ZTUI_DSL_ERRORS=( "0: cannot read file '${file:-<none>}'" )
    return 1
  fi
  ztui_dsl_tokenize_text "${mapfile[$file]}"
}

# ztui_dsl_token_type <index> — print the type of token N (1-based).
ztui_dsl_token_type() {
  emulate -L zsh
  setopt localoptions
  local idx=${1:-1} tok=${ZTUI_DSL_TOKENS[$1]:-}
  print -r -- "${tok%%:*}"
}

# ztui_dsl_token_value <index> — print the (raw) value of token N.
ztui_dsl_token_value() {
  emulate -L zsh
  setopt localoptions
  local tok=${ZTUI_DSL_TOKENS[$1]:-}
  print -r -- "${tok#*:}"
}

# ztui_dsl_token_line <index> — print the source line of token N.
ztui_dsl_token_line() {
  emulate -L zsh
  setopt localoptions
  print -r -- "${ZTUI_DSL_TOKEN_LINES[$1]:-0}"
}
