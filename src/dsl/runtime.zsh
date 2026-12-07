# src/dsl/runtime.zsh — Executes .ztui files via widgets/event loop (pure Zsh)
emulate -L zsh
setopt localoptions

# ztui_dsl_run <file> executes the screens of a .ztui file in order.
#   * Top-level `set` statements seed the variable store first.
#   * Each widget runs through its widget class + ztui_event_loop when
#     those are available (zobj_new / ztui_event_loop); otherwise a
#     plain-text fallback driver reads answers from /dev/tty (or stdin
#     when no tty is present) so .ztui files remain testable headless.
#   * A widget's `var` property (or a slug of its label) names the
#     variable its result is stored under, in the global assoc
#     ZTUI_DSL_VARS. A widget's `next` property jumps to that screen
#     (by name); without it, screens run in file order.
#   * `ZTUI_RESULT` holds the last widget result; the function returns
#     0 on normal completion, 1 on cancel, 2 when the file cannot be
#     read or fails lint.
# Depends on src/dsl/parser.zsh + src/dsl/linter.zsh (sourced when possible).

typeset -g -A ZTUI_DSL_VARS
typeset -g ZTUI_DSL_CURRENT_SCREEN=''

# Widget type -> widget class name (contract § Widgets).
typeset -g -A ZTUI_DSL_WIDGET_CLASS=(
  msgbox MsgBoxWidget
  confirm ConfirmWidget
  input InputBoxWidget
  password InputBoxWidget
  multiselect MultiSelectWidget
  choose SingleSelectWidget
  radiolist SingleSelectWidget
  numselect NumSelectWidget
  gauge GaugeWidget
  spin SpinnerWidget
  tree TreeViewWidget
  form FormWidget
)

_ztui_dsl_ensure_dsl() {
  emulate -L zsh
  setopt localoptions
  (( $+functions[ztui_dsl_parse] && $+functions[ztui_dsl_lint] )) && return 0
  local here=${(%):-%x}
  local dir=${here:h}
  if [[ -r $dir/parser.zsh ]]; then source "$dir/parser.zsh"; fi
  if [[ -r $dir/linter.zsh ]]; then source "$dir/linter.zsh"; fi
  if [[ -n $ZTUI_ROOT ]]; then
    [[ -r $ZTUI_ROOT/src/dsl/parser.zsh ]] && source "$ZTUI_ROOT/src/dsl/parser.zsh"
    [[ -r $ZTUI_ROOT/src/dsl/linter.zsh ]] && source "$ZTUI_ROOT/src/dsl/linter.zsh"
  fi
  (( $+functions[ztui_dsl_parse] && $+functions[ztui_dsl_lint] ))
}

# _ztui_dsl_slug <label> — print a safe variable name for a label.
_ztui_dsl_slug() {
  emulate -L zsh
  setopt localoptions
  local s=${1:-} out=''
  local -a chars=()
  chars=( ${(s::)s} )
  local c=''
  for c in "${chars[@]}"; do
    case $c in
      [A-Za-z0-9_]) out+="$c" ;;
      ' ') out+='_' ;;
      *) ;;
    esac
  done
  [[ -z $out ]] && out=widget
  print -r -- "${(L)out}"
}

# _ztui_dsl_list_split <joined> — split a \x1f-joined list into ZTUI_DSL_LIST.
# (Manual split: the (s:...) flag does not interpret \x1f as a separator.)
typeset -g -a ZTUI_DSL_LIST
_ztui_dsl_list_split() {
  emulate -L zsh
  setopt localoptions
  local sep=$'\x1f'
  local rest=${1:-} item=''
  ZTUI_DSL_LIST=()
  while [[ -n $rest ]]; do
    if [[ $rest == *$sep* ]]; then
      item=${rest%%$sep*}
      rest=${rest#*$sep}
    else
      item=$rest
      rest=''
    fi
    ZTUI_DSL_LIST+=( "$item" )
  done
}

# _ztui_dsl_read_line — read one answer line into ZTUI_DSL_READ.
typeset -g ZTUI_DSL_READ=''
_ztui_dsl_read_line() {
  emulate -L zsh
  setopt localoptions
  local fd=''
  ZTUI_DSL_READ=''
  if [[ -t 0 ]]; then
    IFS= read -r ZTUI_DSL_READ || return 1
  elif { exec {fd}< /dev/tty; } 2>/dev/null; then
    exec {fd}<&-
    IFS= read -r ZTUI_DSL_READ </dev/tty || return 1
  else
    IFS= read -r ZTUI_DSL_READ || return 1
  fi
  return 0
}

# _ztui_dsl_fallback_run <screen-index> <widget-index> — plain-text driver.
# Returns 0 (ok), 1 (cancel), and sets ZTUI_RESULT.
_ztui_dsl_fallback_run() {
  emulate -L zsh
  setopt localoptions
  local -i s=$1 w=$2
  local wprefix="screen:${s}:widget:$w"
  local wtype=${ZTUI_DSL_AST[${wprefix}:type]}
  local wlabel=${ZTUI_DSL_AST[${wprefix}:label]}
  local text='' var=''
  text=$(ztui_dsl_widget_prop "$s" "$w" text 2>/dev/null) || text=''
  var=$(ztui_dsl_widget_prop "$s" "$w" var 2>/dev/null) || var=''
  [[ -z $var ]] && var=$(_ztui_dsl_slug "$wlabel")
  # Answers are read with _ztui_dsl_read_line (fd 0 directly, or
  # /dev/tty when stdin is not a terminal): never via a /dev/stdin
  # redirect, which would reopen a regular file at offset 0.
  local answer=''
  case $wtype in
    msgbox)
      print -u2 -- "[$wlabel] $text"
      print -u2 -- "(press Enter to continue)"
      _ztui_dsl_read_line || true
      ZTUI_RESULT=ok
      ;;
    confirm)
      local yes_label='' no_label=''
      yes_label=$(ztui_dsl_widget_prop "$s" "$w" yes_label 2>/dev/null) || yes_label=Yes
      no_label=$(ztui_dsl_widget_prop "$s" "$w" no_label 2>/dev/null) || no_label=No
      print -u2 -- "[$wlabel] $text [$yes_label/$no_label]"
      _ztui_dsl_read_line || true
      answer=$ZTUI_DSL_READ
      case ${(L)answer} in
        y|yes) ZTUI_RESULT='select:yes'; ZTUI_DSL_VARS[$var]=yes ;;
        *) ZTUI_RESULT='select:no'; ZTUI_DSL_VARS[$var]=no ;;
      esac
      ;;
    input|password)
      local placeholder=''
      placeholder=$(ztui_dsl_widget_prop "$s" "$w" placeholder 2>/dev/null) || placeholder=''
      print -u2 -- "[$wlabel] ${text:-$placeholder}"
      _ztui_dsl_read_line || true
      answer=$ZTUI_DSL_READ
      ZTUI_RESULT="select:$answer"
      ZTUI_DSL_VARS[$var]=$answer
      ;;
    choose|radiolist|multiselect|tree)
      local items_joined=''
      items_joined=$(ztui_dsl_widget_prop "$s" "$w" items 2>/dev/null) || items_joined=''
      _ztui_dsl_list_split "$items_joined"
      local -i n=0
      print -u2 -- "[$wlabel] ${text:-Choose:}"
      for (( n = 1; n <= ${#ZTUI_DSL_LIST}; n++ )); do
        print -u2 -- "  $n) ${ZTUI_DSL_LIST[$n]}"
      done
      if [[ $wtype == multiselect ]]; then
        print -u2 -- "(enter space-separated numbers)"
        _ztui_dsl_read_line || true
      answer=$ZTUI_DSL_READ
        local -a picked=() nums=()
        picked=(); nums=( ${(s: :)answer} )
        # NB: string loop variable — assigning a token such as
        # "America/Regina" to the integer n above would evaluate it
        # as arithmetic (a division) and abort the script.
        local m=''
        for m in "${nums[@]}"; do
          [[ $m =~ '^[0-9]+$' ]] && (( m >= 1 && m <= ${#ZTUI_DSL_LIST} )) && picked+=( "${ZTUI_DSL_LIST[$m]}" )
        done
        # Real MultiSelectWidget returns its selection newline-joined
        # (its default separator is "\n"); the fallback matches that.
        ZTUI_DSL_VARS[$var]="${(F)picked}"
        ZTUI_RESULT="select:${ZTUI_DSL_VARS[$var]}"
      else
        print -u2 -- "(enter a number)"
        _ztui_dsl_read_line || true
      answer=$ZTUI_DSL_READ
        if [[ $answer =~ '^[0-9]+$' ]] && (( answer >= 1 && answer <= ${#ZTUI_DSL_LIST} )); then
          ZTUI_DSL_VARS[$var]=${ZTUI_DSL_LIST[$answer]}
          ZTUI_RESULT="select:${ZTUI_DSL_VARS[$var]}"
        else
          ZTUI_RESULT=cancel
          return 1
        fi
      fi
      ;;
    numselect)
      local minv='' maxv=''
      minv=$(ztui_dsl_widget_prop "$s" "$w" min 2>/dev/null) || minv=0
      maxv=$(ztui_dsl_widget_prop "$s" "$w" max 2>/dev/null) || maxv=100
      print -u2 -- "[$wlabel] ${text:-Enter a number ($minv-$maxv):}"
      _ztui_dsl_read_line || true
      answer=$ZTUI_DSL_READ
      if [[ $answer =~ '^-?[0-9]+$' ]]; then
        ZTUI_DSL_VARS[$var]=$answer
        ZTUI_RESULT="select:$answer"
      else
        ZTUI_RESULT=cancel
        return 1
      fi
      ;;
    gauge|spin)
      local cmd=''
      cmd=$(ztui_dsl_widget_prop "$s" "$w" command 2>/dev/null) || cmd=''
      print -u2 -- "[$wlabel] ${text:-$cmd}"
      ZTUI_RESULT=ok
      ;;
    form)
      local fields_joined=''
      fields_joined=$(ztui_dsl_widget_prop "$s" "$w" fields 2>/dev/null) || fields_joined=''
      _ztui_dsl_list_split "$fields_joined"
      local f=''
      for f in "${ZTUI_DSL_LIST[@]}"; do
        print -u2 -- "[$wlabel] $f:"
        _ztui_dsl_read_line || true
      answer=$ZTUI_DSL_READ
        ZTUI_DSL_VARS[$f]=$answer
      done
      ZTUI_RESULT=ok
      ;;
    *)
      print -u2 -- "ztui: no fallback driver for widget type '$wtype'"
      ZTUI_RESULT=cancel
      return 1
      ;;
  esac
  return 0
}

# _ztui_dsl_widget_run <screen-index> <widget-index> — run one widget via
# the real widget/event-loop stack when available, else the fallback.
_ztui_dsl_widget_run() {
  emulate -L zsh
  setopt localoptions
  local -i s=$1 w=$2
  local wprefix="screen:${s}:widget:$w"
  local wtype=${ZTUI_DSL_AST[${wprefix}:type]}
  local wlabel=${ZTUI_DSL_AST[${wprefix}:label]}
  local var=''
  var=$(ztui_dsl_widget_prop "$s" "$w" var 2>/dev/null) || var=''
  [[ -z $var ]] && var=$(_ztui_dsl_slug "$wlabel")
  # Fire the pre_render hook when the hook registry is loaded.
  (( $+functions[ztui_hook_fire] )) && ztui_hook_fire pre_render "$wtype" "$wlabel"
  if (( $+functions[zobj_new] && $+functions[ztui_event_loop] )); then
    local class=${ZTUI_DSL_WIDGET_CLASS[$wtype]:-}
    if [[ -z $class ]]; then
      print -u2 -- "ztui: unknown widget type '$wtype'"
      ZTUI_RESULT=cancel
      return 1
    fi
    # Build the constructor args: the real widgets read their props
    # at construction time (items/nodes/fields/min/max/password...),
    # so props must be passed to zobj_new, not zobj_set afterwards.
    # List values are newline-joined (that is what the widgets split
    # on); booleans become 0/1. `var` and `next` are DSL-level only.
    # Prop-name mapping (DSL name -> real widget prop):
    #   confirm: text->message, yes_label/no_label->labels,
    #            cancel_button->include_cancel, default_no->default_no
    #   input/password: text->label (password type forces password=1)
    #   tree: items->nodes ("0|1|<label>" lines)
    #   gauge/spin: text->label
    #   multiselect: output_separator->separator
    local -a cargs=()
    cargs+=( "title=$wlabel" )
    local -i k=0 pcount=${ZTUI_DSL_AST[${wprefix}:prop_count]:-0}
    local pkey='' pval='' pkind=''
    local yes_label='Yes' no_label='No' cancel_button=0
    for (( k = 1; k <= pcount; k++ )); do
      pkey=${ZTUI_DSL_AST[${wprefix}:prop:${k}:key]}
      pval=${ZTUI_DSL_AST[${wprefix}:prop:${k}:value]}
      pkind=${ZTUI_DSL_AST[${wprefix}:prop:${k}:kind]}
      case $pkey in
        var|next) continue ;;
      esac
      case $pkind in
        bool)
          case $pval in
            true|1) pval=1 ;;
            *) pval=0 ;;
          esac
          ;;
        list)
          _ztui_dsl_list_split "$pval"
          pval=${(F)ZTUI_DSL_LIST}
          ;;
      esac
      case $wtype in
        confirm)
          case $pkey in
            text) cargs+=( "message=$pval" ) ;;
            yes_label) yes_label=$pval ;;
            no_label) no_label=$pval ;;
            cancel_button) cancel_button=$pval ;;
            *) cargs+=( "$pkey=$pval" ) ;;
          esac
          ;;
        input|password)
          case $pkey in
            text) cargs+=( "label=$pval" ) ;;
            *) cargs+=( "$pkey=$pval" ) ;;
          esac
          ;;
        tree)
          case $pkey in
            items)
              # TreeViewWidget wants nodes as "depth|expanded|label".
              _ztui_dsl_list_split "$pval"
              local -a nodes=()
              local node=''
              for node in "${ZTUI_DSL_LIST[@]}"; do nodes+=( "0|1|$node" ); done
              cargs+=( "nodes=${(F)nodes}" )
              ;;
            *) cargs+=( "$pkey=$pval" ) ;;
          esac
          ;;
        gauge|spin)
          case $pkey in
            text) cargs+=( "label=$pval" ) ;;
            *) cargs+=( "$pkey=$pval" ) ;;
          esac
          ;;
        multiselect)
          case $pkey in
            output_separator) cargs+=( "separator=$pval" ) ;;
            *) cargs+=( "$pkey=$pval" ) ;;
          esac
          ;;
        *) cargs+=( "$pkey=$pval" ) ;;
      esac
    done
    [[ $wtype == confirm ]] && cargs+=( "labels=$yes_label,$no_label" "include_cancel=$cancel_button" )
    [[ $wtype == password ]] && cargs+=( "password=1" )
    local id="dsl_${s}_${w}"
    zobj_new "$class" "$id" "${cargs[@]}" || { ZTUI_RESULT=cancel; return 1; }
    local rc=0
    if [[ $wtype == spin ]] && (( ${+functions[SpinnerWidget_start]} )) && (( ${+functions[ztui_event_begin]} )); then
      # SpinnerWidget owns start/poll/tick, but its own run loop never
      # refreshes the screen and the generic event loop never starts
      # the command (and would wait for a key even after it finished).
      # Drive it here: start, then tick + render + refresh until the
      # command finishes; ESC kills it via the widget's handle_key.
      if ztui_event_begin; then
        zobj_call "$id" measure
        zobj_call "$id" layout
        if SpinnerWidget_start "$id"; then
          zcurses timeout ztui_main 100
          local spin_done=0
          while (( ! spin_done )); do
            SpinnerWidget_tick "$id"
            zobj_call "$id" render ztui_main
            zcurses refresh ztui_main 2>/dev/null
            zcurses refresh 2>/dev/null
            if SpinnerWidget_poll "$id"; then
              spin_done=1
            elif zcurses input ztui_main ZTUI_KEY ZTUI_KKEY; then
              local skey=''
              skey=$(ztui_event_key_decode)
              if [[ $skey == esc ]]; then
                zobj_call "$id" handle_key esc
                spin_done=1
              fi
            fi
          done
          zcurses timeout ztui_main -1
        fi
        ztui_event_finish
        ZTUI_RESULT=$ZOBJ_RESULT
        [[ $ZTUI_RESULT == quit ]] && ZTUI_RESULT=cancel
        rc=0
      else
        ZTUI_RESULT=cancel
        rc=1
      fi
    else
      ztui_event_loop "$id"
      rc=$?
    fi
    # FormWidget puts its answers in the `result` prop (key=value lines).
    if [[ $wtype == form && $ZTUI_RESULT == ok ]]; then
      local res=''
      res=$(zobj_get "$id" result 2>/dev/null) || res=''
      local line=''
      while IFS= read -r line; do
        [[ $line == *=* ]] || continue
        ZTUI_DSL_VARS[${line%%=*}]=${line#*=}
      done <<< "$res"
    fi
    zobj_destroy "$id" 2>/dev/null || true
    (( $+functions[ztui_hook_fire] )) && ztui_hook_fire post_input "$wtype" "$wlabel" "$ZTUI_RESULT"
    case $ZTUI_RESULT in
      select:*)
        ZTUI_DSL_VARS[$var]=${ZTUI_RESULT#select:}
        (( $+functions[ztui_hook_fire] )) && ztui_hook_fire on_select "$wtype" "$wlabel" "${ZTUI_RESULT#select:}"
        ;;
      ok) ;;
      cancel)
        # ESC is the only way to dismiss a gauge (the event loop
        # turns ESC into cancel before the widget sees it), so for a
        # gauge cancel means "done", not "abort". For a spinner,
        # cancel means the background command failed (or was killed),
        # which aborts the flow.
        if [[ $wtype == gauge ]]; then
          return 0
        fi
        return 1
        ;;
      quit)
        # Gauge/Spinner only quit on ESC, which is how the user
        # dismisses them: treat it as done, not as a cancel.
        if [[ $wtype == gauge || $wtype == spin ]]; then
          return 0
        fi
        return 1
        ;;
      *) ;;
    esac
    return $rc
  else
    _ztui_dsl_fallback_run "$s" "$w"
    local rc=$?
    (( $+functions[ztui_hook_fire] )) && ztui_hook_fire post_input "$wtype" "$wlabel" "$ZTUI_RESULT"
    return $rc
  fi
}

# ztui_dsl_run <file>
ztui_dsl_run() {
  emulate -L zsh
  setopt localoptions
  local file=${1:-}
  _ztui_dsl_ensure_dsl || return 2
  if [[ -z $file || ! -r $file ]]; then
    print -u2 -- "ztui: cannot read .ztui file '${file:-<none>}'"
    return 2
  fi
  local lint_out=''
  lint_out=$(ztui_dsl_lint "$file")
  local lint_rc=$?
  if (( lint_rc != 0 )); then
    print -r -- "$lint_out"
    return 2
  fi
  ztui_dsl_parse "$file" || return 2
  # Seed variables from top-level set statements.
  local -i i=0 j=0
  local -i setcount=${ZTUI_DSL_AST[set_count]:-0}
  for (( i = 1; i <= setcount; i++ )); do
    ZTUI_DSL_VARS[${ZTUI_DSL_AST[set:${i}:key]}]=${ZTUI_DSL_AST[set:${i}:value]}
  done
  # Apply a top-level theme when present.
  local theme=''
  theme=${ZTUI_DSL_VARS[theme]:-}
  if [[ -n $theme ]] && (( $+functions[ztui_theme_apply] )); then
    ztui_theme_apply "$theme"
  fi
  local -i scount=${ZTUI_DSL_AST[screen_count]:-0}
  if (( scount == 0 )); then
    print -u2 -- "ztui: file defines no screens"
    return 0
  fi
  local -i current=1
  local -i guard=0
  while (( current >= 1 && current <= scount )); do
    (( guard++ ))
    if (( guard > 1000 )); then
      print -u2 -- "ztui: screen navigation loop exceeded 1000 steps (check 'next' targets)"
      return 1
    fi
    ZTUI_DSL_CURRENT_SCREEN=${ZTUI_DSL_AST[screen:${current}:name]}
    local -i wcount=${ZTUI_DSL_AST[screen:${current}:widget_count]:-0}
    local next_screen=''
    for (( j = 1; j <= wcount; j++ )); do
      if ! _ztui_dsl_widget_run "$current" "$j"; then
        return 1
      fi
      local nv=''
      nv=$(ztui_dsl_widget_prop "$current" "$j" next 2>/dev/null) || nv=''
      [[ -n $nv ]] && next_screen=$nv
    done
    if [[ -n $next_screen ]]; then
      local -i ni=0
      if ni=$(ztui_dsl_screen_index "$next_screen"); then
        current=$ni
      else
        print -u2 -- "ztui: next screen '$next_screen' does not exist"
        return 1
      fi
    else
      (( current++ ))
    fi
  done
  return 0
}

# ztui_dsl_var <name> — print one bound variable (empty when unset).
ztui_dsl_var() {
  emulate -L zsh
  setopt localoptions
  print -r -- "${ZTUI_DSL_VARS[$1]:-}"
}
