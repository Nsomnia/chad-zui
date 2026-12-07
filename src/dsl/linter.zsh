# src/dsl/linter.zsh — Static validator for .ztui files (pure Zsh)
emulate -L zsh
setopt localoptions

# ztui_dsl_lint <file> prints one "file:line: severity: message" line per
# finding to stdout and returns 0 when there are no errors (warnings are
# allowed), 1 when any error was found, 2 when the file cannot be read.
# Checks: lex/parse errors, duplicate screen names, unknown widget types,
# unknown or mistyped properties, missing required properties, empty
# screens, dangling next/on_select targets, duplicate properties,
# contradictory numeric constraints (min > max, char-limit <= 0), unknown
# themes, and duplicate top-level set keys.
# Depends on src/dsl/parser.zsh (sourced automatically when possible).

typeset -g -a ZTUI_DSL_LINT_ERRORS ZTUI_DSL_LINT_WARNINGS

# Known widget types and their allowed / required properties.
# Format: "type|allowed,props|required,props" (empty required = none).
typeset -g -a ZTUI_DSL_WIDGET_SPECS=(
  'msgbox|text,scroll,timeout,title,var,next|text'
  'confirm|text,yes_label,no_label,cancel_button,default_no,title,var,next|text'
  'input|text,placeholder,value,char_limit,password,validate,title,var,next|'
  'password|text,placeholder,value,char_limit,validate,title,var,next|'
  'multiselect|items,selected,min,max,output_separator,title,var,next|items'
  'choose|items,selected,title,var,next|items'
  'radiolist|items,selected,title,var,next|items'
  'numselect|min,max,step,value,title,var,next|min,max'
  'gauge|text,percent,title,var,next|'
  'spin|command,text,title,var,next|command'
  'tree|items,selected,title,var,next|items'
  'form|fields,title,var,next|fields'
)

_ztui_dsl_ensure_parser() {
  emulate -L zsh
  setopt localoptions
  (( $+functions[ztui_dsl_parse] )) && return 0
  local here=${(%):-%x}
  local dir=${here:h}
  if [[ -r $dir/parser.zsh ]]; then
    source "$dir/parser.zsh"
  elif [[ -n $ZTUI_ROOT && -r $ZTUI_ROOT/src/dsl/parser.zsh ]]; then
    source "$ZTUI_ROOT/src/dsl/parser.zsh"
  else
    print -u2 -- "ztui: linter needs src/dsl/parser.zsh (set ZTUI_ROOT or source it first)"
    return 1
  fi
  (( $+functions[ztui_dsl_parse] ))
}

_ztui_dsl_lint_spec() {
  emulate -L zsh
  setopt localoptions
  local spec=''
  for spec in "${ZTUI_DSL_WIDGET_SPECS[@]}"; do
    if [[ ${spec%%|*} == $1 ]]; then
      print -r -- "$spec"
      return 0
    fi
  done
  return 1
}

_ztui_dsl_lint_is_number() {
  emulate -L zsh
  setopt localoptions
  [[ $1 =~ '^-?[0-9]+(\.[0-9]+)?$' ]]
}

# ztui_dsl_lint <file>
ztui_dsl_lint() {
  emulate -L zsh
  setopt localoptions
  zmodload zsh/pcre 2>/dev/null
  local file=${1:-}
  ZTUI_DSL_LINT_ERRORS=()
  ZTUI_DSL_LINT_WARNINGS=()
  if [[ -z $file || ! -r $file ]]; then
    print -r -- "${file:-<none>}:0: error: cannot read file"
    return 2
  fi
  _ztui_dsl_ensure_parser || return 2
  local -i i=0 j=0 k=0
  local err=''
  # Lex/parse errors are errors; parsing still populates a partial AST.
  if ! ztui_dsl_parse "$file"; then
    for err in "${ZTUI_DSL_ERRORS[@]}"; do
      ZTUI_DSL_LINT_ERRORS+=( "${err%%:*}: error: ${err#*: }" )
    done
  fi
  local -i scount=${ZTUI_DSL_AST[screen_count]:-0}
  local -A seen_screens=()
  seen_screens=()
  for (( i = 1; i <= scount; i++ )); do
    local sname=${ZTUI_DSL_AST[screen:${i}:name]} sline=${ZTUI_DSL_AST[screen:${i}:line]:-0}
    local -i wcount=${ZTUI_DSL_AST[screen:${i}:widget_count]:-0}
    if (( ${+seen_screens[$sname]} )); then
      ZTUI_DSL_LINT_ERRORS+=( "$sline: error: duplicate screen name '$sname'" )
    else
      seen_screens[$sname]=1
    fi
    if (( wcount == 0 )); then
      ZTUI_DSL_LINT_WARNINGS+=( "$sline: warning: screen '$sname' has no widgets" )
    fi
    for (( j = 1; j <= wcount; j++ )); do
      local wprefix="screen:${i}:widget:$j"
      local wtype=${ZTUI_DSL_AST[${wprefix}:type]} wline=${ZTUI_DSL_AST[${wprefix}:line]:-0}
      local wlabel=${ZTUI_DSL_AST[${wprefix}:label]}
      local spec=''
      if ! spec=$(_ztui_dsl_lint_spec "$wtype"); then
        ZTUI_DSL_LINT_ERRORS+=( "$wline: error: unknown widget type '$wtype'" )
        continue
      fi
      local allowed='' required=''
      allowed=${spec#*|}
      allowed=${allowed%%|*}
      required=${spec##*|}
      local -i pcount=${ZTUI_DSL_AST[${wprefix}:prop_count]:-0}
      local -A seen_props=()
      seen_props=()
      for (( k = 1; k <= pcount; k++ )); do
        local pkey=${ZTUI_DSL_AST[${wprefix}:prop:${k}:key]}
        local pval=${ZTUI_DSL_AST[${wprefix}:prop:${k}:value]}
        local pkind=${ZTUI_DSL_AST[${wprefix}:prop:${k}:kind]}
        local pline=${ZTUI_DSL_AST[${wprefix}:prop:${k}:line]:-0}
        if (( ${+seen_props[$pkey]} )); then
          ZTUI_DSL_LINT_ERRORS+=( "$pline: error: duplicate property '$pkey' on widget '$wtype'" )
        else
          seen_props[$pkey]=1
        fi
        case ",$allowed," in
          *",$pkey,"*) ;;
          *) ZTUI_DSL_LINT_ERRORS+=( "$pline: error: unknown property '$pkey' on widget '$wtype'" ) ;;
        esac
        # Per-property value checks.
        case $pkey in
          min|max|step|value|char_limit|timeout|percent)
            if [[ $pkind != number ]]; then
              ZTUI_DSL_LINT_ERRORS+=( "$pline: error: property '$pkey' must be a number, got $pkind" )
            elif ! _ztui_dsl_lint_is_number "$pval"; then
              ZTUI_DSL_LINT_ERRORS+=( "$pline: error: property '$pkey' is not a valid number: '$pval'" )
            fi
            ;;
          scroll|cancel_button|default_no|password)
            if [[ $pkind != bool ]]; then
              ZTUI_DSL_LINT_ERRORS+=( "$pline: error: property '$pkey' must be true or false, got $pkind" )
            fi
            ;;
          items|selected|fields)
            if [[ $pkind != list ]]; then
              ZTUI_DSL_LINT_ERRORS+=( "$pline: error: property '$pkey' must be a list, got $pkind" )
            elif [[ -z $pval ]]; then
              ZTUI_DSL_LINT_ERRORS+=( "$pline: error: property '$pkey' must not be an empty list" )
            fi
            ;;
          next)
            if [[ $pkind != string && $pkind != ident ]]; then
              ZTUI_DSL_LINT_ERRORS+=( "$pline: error: property 'next' must be a screen name string, got $pkind" )
            fi
            ;;
          validate)
            if [[ $pkind != string ]]; then
              ZTUI_DSL_LINT_ERRORS+=( "$pline: error: property 'validate' must be a regex string, got $pkind" )
            elif ! pcre_compile -- "$pval" 2>/dev/null; then
              ZTUI_DSL_LINT_ERRORS+=( "$pline: error: property 'validate' is not a valid regex: '$pval'" )
            fi
            ;;
        esac
      done
      # Required properties.
      if [[ -n $required ]]; then
        local -a reqs=()
        reqs=( "${(@s:,:)required}" )
        local req=''
        for req in "${reqs[@]}"; do
          if (( ! ${+seen_props[$req]} )); then
            ZTUI_DSL_LINT_ERRORS+=( "$wline: error: widget '$wtype' is missing required property '$req'" )
          fi
        done
      fi
      # Numeric constraint checks.
      local minv='' maxv='' clim=''
      for (( k = 1; k <= pcount; k++ )); do
        case ${ZTUI_DSL_AST[${wprefix}:prop:${k}:key]} in
          min) minv=${ZTUI_DSL_AST[${wprefix}:prop:${k}:value]} ;;
          max) maxv=${ZTUI_DSL_AST[${wprefix}:prop:${k}:value]} ;;
          char_limit) clim=${ZTUI_DSL_AST[${wprefix}:prop:${k}:value]} ;;
        esac
      done
      if [[ -n $minv && -n $maxv ]] && _ztui_dsl_lint_is_number "$minv" && _ztui_dsl_lint_is_number "$maxv"; then
        if (( minv > maxv )); then
          ZTUI_DSL_LINT_ERRORS+=( "$wline: error: widget '$wtype' has min ($minv) greater than max ($maxv)" )
        fi
      fi
      if [[ -n $clim ]] && _ztui_dsl_lint_is_number "$clim" && (( clim <= 0 )); then
        ZTUI_DSL_LINT_ERRORS+=( "$wline: error: widget '$wtype' has char_limit ($clim) that must be greater than 0" )
      fi
      # Dangling next targets (checked after all screens are known).
      local nextv=''
      nextv=$(ztui_dsl_widget_prop "$i" "$j" next 2>/dev/null) || nextv=''
      if [[ -n $nextv ]]; then
        local -i found=0
        local -i si=0
        for (( si = 1; si <= scount; si++ )); do
          [[ ${ZTUI_DSL_AST[screen:${si}:name]} == $nextv ]] && found=1
        done
        if (( ! found )); then
          ZTUI_DSL_LINT_ERRORS+=( "$wline: error: widget '$wtype' has next = '$nextv' but no screen named '$nextv' exists" )
        fi
      fi
      if [[ -z $wlabel ]]; then
        ZTUI_DSL_LINT_WARNINGS+=( "$wline: warning: widget '$wtype' has no label" )
      fi
    done
  done
  # Top-level set keys: duplicates and unknown theme values.
  local -i setcount=${ZTUI_DSL_AST[set_count]:-0}
  local -A seen_sets=()
  seen_sets=()
  for (( i = 1; i <= setcount; i++ )); do
    local skey=${ZTUI_DSL_AST[set:${i}:key]} sval=${ZTUI_DSL_AST[set:${i}:value]} sline=${ZTUI_DSL_AST[set:${i}:line]:-0}
    if (( ${+seen_sets[$skey]} )); then
      ZTUI_DSL_LINT_ERRORS+=( "$sline: error: duplicate top-level set '$skey'" )
    else
      seen_sets[$skey]=1
    fi
    if [[ $skey == theme ]]; then
      case $sval in
        dialog_classic|tty_monochrome|modern_dark) ;;
        *) ZTUI_DSL_LINT_ERRORS+=( "$sline: error: unknown theme '$sval' (expected dialog_classic, tty_monochrome or modern_dark)" ) ;;
      esac
    fi
  done
  if (( scount == 0 )); then
    ZTUI_DSL_LINT_WARNINGS+=( "0: warning: file defines no screens" )
  fi
  local finding=''
  for finding in "${ZTUI_DSL_LINT_ERRORS[@]}"; do
    print -r -- "$file:${finding}"
  done
  for finding in "${ZTUI_DSL_LINT_WARNINGS[@]}"; do
    print -r -- "$file:${finding}"
  done
  (( ${#ZTUI_DSL_LINT_ERRORS} == 0 ))
}
