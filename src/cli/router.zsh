# src/cli/router.zsh — Subcommand dispatcher & global flag parser (zparseopts)
emulate -L zsh
setopt localoptions

# Router state, filled by ztui_router_parse for the current invocation.
# ZTUI_OPTS: valued options (keys like --title; a leading '=' from the
# --opt=value form is stripped). ZTUI_FLAGS: bare flags that were present.
# ZTUI_ARGS: positional arguments left after option parsing (zparseopts
# only strips options from its own function's "$@", so the leftovers are
# handed back through this array). ZTUI_MODE: the subcommand being run.
# ZTUI_TITLE / ZTUI_THEME_NAME / ZTUI_TIMEOUT: resolved global flags.
# NOTE: the theme NAME lives in ZTUI_THEME_NAME on purpose. ZTUI_THEME is
# the theme engine's associative array of role->colour pairs; a scalar
# assignment here used to wipe it (see tests/unit/test_theme.zsh).
typeset -gA ZTUI_OPTS=()
typeset -ga ZTUI_FLAGS=()
typeset -ga ZTUI_ARGS=()
typeset -g ZTUI_MODE=
typeset -g ZTUI_TITLE=
typeset -g ZTUI_THEME_NAME=dialog_classic
typeset -g ZTUI_TIMEOUT=

# All options any mode accepts. zparseopts specs: a name with one leading
# dash matches the GNU-style two-dash form on the command line; a trailing
# ':' means the option takes a mandatory argument.
typeset -ga ZTUI_ROUTER_SPECS=(
  -title: -timeout: -theme:
  -placeholder: -value: -char-limit: -validate:
  -min: -max: -step: -output-separator:
  -ok-label: -cancel-label: -yes-label: -no-label:
  -scroll -cancel-button -default-no -password -help
)

# ztui_router_parse — run zparseopts over "$@" and fill ZTUI_OPTS /
# ZTUI_FLAGS / ZTUI_ARGS (leftovers), resolving the global flags.
# Returns 1 when an option is missing its required argument.
ztui_router_parse() {
  emulate -L zsh
  setopt localoptions
  ZTUI_OPTS=()
  ZTUI_FLAGS=()
  ZTUI_ARGS=()
  local -A _opts
  local -a _flags
  zparseopts -D -E -a _flags -A _opts -- $ZTUI_ROUTER_SPECS || return 1
  ZTUI_ARGS=("$@")
  # zparseopts stops at a `--` separator but leaves it in place; drop
  # that one separator so the command after it becomes positional.
  if [[ ${ZTUI_ARGS[1]:-} == -- ]]; then
    ZTUI_ARGS=("${ZTUI_ARGS[2,-1]}")
  fi
  # zparseopts has no special --opt=value handling: the value arrives as
  # "=value". Strip one leading '=' from every valued option.
  # NOTE: do NOT iterate ${(kv)_opts} as key/value pairs — a bare flag
  # stored with an empty value drops out of the (kv) expansion and
  # misaligns every pair after it. Iterate the keys instead.
  local k v
  for k in ${(k)_opts}; do
    v=${_opts[$k]#=}
    ZTUI_OPTS[$k]=$v
  done
  local f
  for f in $_flags; do
    ZTUI_FLAGS+=("$f")
  done
  ZTUI_TITLE=${ZTUI_OPTS[--title]:-}
  ZTUI_THEME_NAME=${ZTUI_OPTS[--theme]:-dialog_classic}
  ZTUI_TIMEOUT=${ZTUI_OPTS[--timeout]:-}
  return 0
}

# _ztui_opt <name> [default] — print a valued option or its default.
_ztui_opt() {
  emulate -L zsh
  setopt localoptions
  local name=$1 default=${2:-}
  if (( ${+ZTUI_OPTS[$name]} )); then
    print -r -- "${ZTUI_OPTS[$name]}"
  else
    print -r -- "$default"
  fi
}

# _ztui_has_flag <name> — true when a bare flag was given.
_ztui_has_flag() {
  emulate -L zsh
  setopt localoptions
  local name=$1 f
  for f in $ZTUI_FLAGS; do
    [[ $f == $name ]] && return 0
  done
  return 1
}

# _ztui_check_unknown_opts — fail when a positional still looks like an
# option (an option zparseopts did not recognise). Returns 0 when clean.
_ztui_check_unknown_opts() {
  emulate -L zsh
  setopt localoptions
  local a
  for a in "$@"; do
    if [[ $a == --* ]]; then
      print -u2 "ztui: unknown option [$a] for mode [$ZTUI_MODE]"
      ztui_help "$ZTUI_MODE"
      return 2
    fi
  done
  return 0
}

# _ztui_apply_theme — apply the selected theme preset when the theme
# engine (Agent B) is present; otherwise silently keep the default.
_ztui_apply_theme() {
  emulate -L zsh
  setopt localoptions
  if (( ${+functions[ztui_theme_detect]} )); then
    ztui_theme_detect 2>/dev/null
  fi
  if (( ${+functions[ztui_theme_apply]} )); then
    ztui_theme_apply "$ZTUI_THEME_NAME" 2>/dev/null
  fi
  return 0
}

# _ztui_widget_ready <class> — true when the widget class has a render
# method (directly or via BaseWidget) or a <Class>_run driver. Used to
# report a clean "not implemented yet" instead of looping forever.
_ztui_widget_ready() {
  emulate -L zsh
  setopt localoptions
  local class=$1
  (( ${+functions[${class}_render]} )) && return 0
  (( ${+functions[BaseWidget_render]} )) && return 0
  (( ${+functions[${class}_run]} )) && return 0
  return 1
}

# _ztui_not_implemented <class> — the standard message for a widget that
# does not exist yet in the parallel build.
_ztui_not_implemented() {
  emulate -L zsh
  setopt localoptions
  print -u2 "ztui: widget [$1] is not implemented yet (Agent C work in progress)"
  return 1
}

# --- Mode handlers ---------------------------------------------------------
# Widget interface convention (Agent C): constructors take key=value
# arguments (parsed by ztui_widget_args inside BaseWidget_constructor)
# plus plain positional data, which lands in ZTUI_WIDGET_REST. Config
# the constructor consumes (labels, min/max, separator, ...) MUST be
# passed as key=value constructor arguments — post-creation zobj_set is
# only safe for props read at render/layout time (title, timeout).
# Every handler below therefore builds its key=value argument list
# first and passes it to zobj_new, then runs the standard event loop
# (or the widget's <Class>_run driver when one exists).

_ztui_mode_msgbox() {
  emulate -L zsh
  setopt localoptions
  _ztui_check_unknown_opts "$@" || return $?
  local text
  if (( $# > 0 )); then
    text="${(j: :)@}"
  elif (( ${#ZTUI_PIPE_ITEMS} > 0 )); then
    text="${(F)ZTUI_PIPE_ITEMS}"
  else
    text=""
  fi
  local -a cargs
  cargs=("title=${ZTUI_TITLE:-Info}" "text=$text")
  cargs+=("buttons=$(_ztui_opt --ok-label OK)")
  _ztui_has_flag --scroll && cargs+=("scroll=1")
  [[ -n $ZTUI_TIMEOUT ]] && cargs+=("timeout=$ZTUI_TIMEOUT")
  _ztui_widget_ready MsgBoxWidget || { _ztui_not_implemented MsgBoxWidget; return 1; }
  zobj_new MsgBoxWidget ztui_msgbox "${cargs[@]}" || return 1
  _ztui_apply_theme
  ztui_event_loop ztui_msgbox
  (( ZTUI_EVENT_STATUS == 130 )) && { zobj_destroy ztui_msgbox; return 130; }
  local st=$?
  zobj_destroy ztui_msgbox
  case $ZTUI_RESULT in
    ok|select:*|timeout) return 0 ;;
    *) return 1 ;;
  esac
}

_ztui_mode_confirm() {
  emulate -L zsh
  setopt localoptions
  _ztui_check_unknown_opts "$@" || return $?
  local text="${(j: :)@}"
  local -a cargs
  cargs=("title=${ZTUI_TITLE:-Confirm}" "message=$text")
  cargs+=("labels=$(_ztui_opt --yes-label Yes),$(_ztui_opt --no-label No)")
  _ztui_has_flag --cancel-button && cargs+=("include_cancel=1")
  _ztui_has_flag --default-no && cargs+=("default_no=1")
  [[ -n $ZTUI_TIMEOUT ]] && cargs+=("timeout=$ZTUI_TIMEOUT")
  _ztui_widget_ready ConfirmWidget || { _ztui_not_implemented ConfirmWidget; return 1; }
  zobj_new ConfirmWidget ztui_confirm "${cargs[@]}" || return 1
  _ztui_apply_theme
  ztui_event_loop ztui_confirm
  (( ZTUI_EVENT_STATUS == 130 )) && { zobj_destroy ztui_confirm; return 130; }
  zobj_destroy ztui_confirm
  case $ZTUI_RESULT in
    select:yes|ok) return 0 ;;
    *) return 1 ;;
  esac
}

_ztui_mode_multiselect() {
  emulate -L zsh
  setopt localoptions
  _ztui_check_unknown_opts "$@" || return $?
  local -a items
  if (( $# > 0 )); then
    items=("$@")
  else
    items=($ZTUI_PIPE_ITEMS)
  fi
  local -a cargs
  cargs=("title=${ZTUI_TITLE:-Select}")
  cargs+=("items=${(F)items}")
  cargs+=("min=$(_ztui_opt --min 0)")
  cargs+=("max=$(_ztui_opt --max 0)")
  # The widget prop is `separator`; the CLI flag is --output-separator.
  # A literal two-character '\n' from the shell means a real newline.
  local sep
  sep=$(_ztui_opt --output-separator $'\n')
  [[ $sep == '\n' ]] && sep=$'\n'
  cargs+=("separator=$sep")
  [[ -n $ZTUI_TIMEOUT ]] && cargs+=("timeout=$ZTUI_TIMEOUT")
  _ztui_widget_ready MultiSelectWidget || { _ztui_not_implemented MultiSelectWidget; return 1; }
  zobj_new MultiSelectWidget ztui_multi "${cargs[@]}" || return 1
  _ztui_apply_theme
  ztui_event_loop ztui_multi
  (( ZTUI_EVENT_STATUS == 130 )) && { zobj_destroy ztui_multi; return 130; }
  zobj_destroy ztui_multi
  case $ZTUI_RESULT in
    select:*) print -r -- "${ZTUI_RESULT#select:}"; return 0 ;;
    *) return 1 ;;
  esac
}

_ztui_mode_choose() {
  emulate -L zsh
  setopt localoptions
  _ztui_check_unknown_opts "$@" || return $?
  local -a items
  if (( $# > 0 )); then
    items=("$@")
  else
    items=($ZTUI_PIPE_ITEMS)
  fi
  if (( ${#items} == 0 )); then
    print -u2 "ztui choose: no items given (pass items or pipe them on stdin)"
    ztui_help choose
    return 2
  fi
  local -a cargs
  cargs=("title=${ZTUI_TITLE:-Choose}")
  cargs+=("items=${(F)items}")
  [[ -n $ZTUI_TIMEOUT ]] && cargs+=("timeout=$ZTUI_TIMEOUT")
  _ztui_widget_ready SingleSelectWidget || { _ztui_not_implemented SingleSelectWidget; return 1; }
  zobj_new SingleSelectWidget ztui_choose "${cargs[@]}" || return 1
  _ztui_apply_theme
  ztui_event_loop ztui_choose
  (( ZTUI_EVENT_STATUS == 130 )) && { zobj_destroy ztui_choose; return 130; }
  zobj_destroy ztui_choose
  case $ZTUI_RESULT in
    select:*) print -r -- "${ZTUI_RESULT#select:}"; return 0 ;;
    *) return 1 ;;
  esac
}

_ztui_mode_input() {
  emulate -L zsh
  setopt localoptions
  _ztui_check_unknown_opts "$@" || return $?
  local password=0
  [[ $ZTUI_MODE == password ]] && password=1
  _ztui_has_flag --password && password=1
  local -a cargs
  cargs=("title=${ZTUI_TITLE:-Input}")
  cargs+=("value=$(_ztui_opt --value)")
  cargs+=("placeholder=$(_ztui_opt --placeholder)")
  cargs+=("char_limit=$(_ztui_opt --char-limit 0)")
  cargs+=("password=$password")
  cargs+=("validate=$(_ztui_opt --validate)")
  [[ -n $ZTUI_TIMEOUT ]] && cargs+=("timeout=$ZTUI_TIMEOUT")
  _ztui_widget_ready InputBoxWidget || { _ztui_not_implemented InputBoxWidget; return 1; }
  zobj_new InputBoxWidget ztui_input "${cargs[@]}" || return 1
  _ztui_apply_theme
  ztui_event_loop ztui_input
  (( ZTUI_EVENT_STATUS == 130 )) && { zobj_destroy ztui_input; return 130; }
  local result=$ZTUI_RESULT
  local value
  value=$(zobj_get ztui_input result 2>/dev/null) || value=
  [[ -z $value ]] && value=$(zobj_get ztui_input text 2>/dev/null) || value=
  zobj_destroy ztui_input
  case $result in
    select:*)
      print -r -- "${result#select:}"
      return 0
      ;;
    ok)
      [[ -n $value ]] && print -r -- "$value"
      return 0
      ;;
    *) return 1 ;;
  esac
}

_ztui_mode_numselect() {
  emulate -L zsh
  setopt localoptions
  _ztui_check_unknown_opts "$@" || return $?
  local -a cargs
  cargs=("title=${ZTUI_TITLE:-Number}")
  cargs+=("min=$(_ztui_opt --min 0)")
  cargs+=("max=$(_ztui_opt --max 100)")
  cargs+=("step=$(_ztui_opt --step 1)")
  cargs+=("value=$(_ztui_opt --value)")
  [[ -n $ZTUI_TIMEOUT ]] && cargs+=("timeout=$ZTUI_TIMEOUT")
  _ztui_widget_ready NumSelectWidget || { _ztui_not_implemented NumSelectWidget; return 1; }
  zobj_new NumSelectWidget ztui_num "${cargs[@]}" || return 1
  _ztui_apply_theme
  ztui_event_loop ztui_num
  (( ZTUI_EVENT_STATUS == 130 )) && { zobj_destroy ztui_num; return 130; }
  local result=$ZTUI_RESULT
  local value
  value=$(zobj_get ztui_num value 2>/dev/null) || value=
  zobj_destroy ztui_num
  case $result in
    select:*)
      print -r -- "${result#select:}"
      return 0
      ;;
    ok)
      [[ -n $value ]] && print -r -- "$value"
      return 0
      ;;
    *) return 1 ;;
  esac
}

# _ztui_mode_gauge — stdin-driven progress bar. The widget consumes stdin
# itself (GaugeWidget_update per line), so the router drives it directly
# instead of the key-based event loop: stdout goes to /dev/tty, stdin
# stays the producer's pipe, and zselect multiplexes the pipe against
# the terminal so a lone ESC still aborts (status 130). EOF ends the
# gauge with status 0.
_ztui_mode_gauge() {
  emulate -L zsh
  setopt localoptions
  _ztui_check_unknown_opts "$@" || return $?
  if [[ -t 0 ]]; then
    print -u2 "ztui gauge: stdin must be a pipe of percentages (0-100) and XXX status blocks"
    ztui_help gauge
    return 2
  fi
  _ztui_widget_ready GaugeWidget || { _ztui_not_implemented GaugeWidget; return 1; }
  zobj_new GaugeWidget ztui_gauge "title=${ZTUI_TITLE:-Progress}" || return 1
  _ztui_apply_theme
  ztui_tty_open || { zobj_destroy ztui_gauge; return 1; }
  ztui_tty_attach_stdout || { zobj_destroy ztui_gauge; return 1; }
  zcurses init || { print -u2 "ztui: zcurses init failed"; ztui_tty_detach; zobj_destroy ztui_gauge; return 1; }
  ZTUI_CURSES_ACTIVE=1
  _ztui_event_main_window || { ztui_teardown_curses; zobj_destroy ztui_gauge; return 1; }
  zobj_call ztui_gauge measure
  zobj_call ztui_gauge layout
  zobj_call ztui_gauge render ztui_main
  zcurses refresh ztui_main 2>/dev/null
  # NOTE: `status` is a read-only special parameter in zsh, so the exit
  # status lives in `gstatus` here.
  local gstatus=0 line
  local -A ready
  # Builtins are in neither $functions nor $commands; test the module.
  if zmodload -e zsh/zselect 2>/dev/null; then
    while true; do
      ready=()
      if zselect -A ready -t 50 -r 0 -r $ZTUI_TTY_FD; then
        if (( ${+ready[0]} )); then
          if IFS= read -r line; then
            GaugeWidget_update ztui_gauge "$line"
            zobj_call ztui_gauge render ztui_main
            zcurses refresh ztui_main 2>/dev/null
          else
            break
          fi
        fi
        if (( ${+ready[$ZTUI_TTY_FD]} )); then
          local ch n
          if sysread -i $ZTUI_TTY_FD -s 8 -c n ch 2>/dev/null; then
            # A lone ESC byte quits; longer sequences are arrow/function
            # keys and are ignored.
            if [[ $ch == $'\e' ]]; then
              gstatus=130
              break
            fi
          fi
        fi
      fi
      # zselect timeout (status 1): nothing ready; loop again.
    done
  else
    # No zselect: blocking feed to EOF (no ESC handling).
    GaugeWidget_feed ztui_gauge ztui_main
    zcurses refresh ztui_main 2>/dev/null
  fi
  ztui_teardown_curses
  zobj_destroy ztui_gauge
  return $gstatus
}

# _ztui_mode_spin — spinner around a command. SpinnerWidget_run owns the
# start/poll/render loop (it renders into a window it is given), so the
# router only sets curses up and tears it down; the return status is the
# command's exit status. Known limitation: ESC is not polled while _run
# is driving the animation (the widget's handle_key ESC path only works
# through the event loop, which cannot run the command).
_ztui_mode_spin() {
  emulate -L zsh
  setopt localoptions
  if (( $# == 0 )); then
    print -u2 "ztui spin: no command given (usage: ztui spin -- <command...>)"
    ztui_help spin
    return 2
  fi
  _ztui_widget_ready SpinnerWidget || { _ztui_not_implemented SpinnerWidget; return 1; }
  # Shell-quote each word so eval in SpinnerWidget_start reproduces the
  # exact argument list (e.g. echo "a b" stays two words, not three).
  local cmdstr="${(q)@}"
  zobj_new SpinnerWidget ztui_spin "title=${ZTUI_TITLE:-Working...}" "command=$cmdstr" || return 1
  _ztui_apply_theme
  ztui_event_begin || { zobj_destroy ztui_spin; return 1; }
  zobj_call ztui_spin measure
  zobj_call ztui_spin layout
  SpinnerWidget_run ztui_spin ztui_main
  local st=$?
  ztui_event_finish
  zobj_destroy ztui_spin
  return $st
}

# _ztui_translate_tree_node <spec> — print one or more tree node lines
# ("depth|expanded|label"). A spec already containing '|' passes through
# unchanged; a path like a/b/c becomes depth-0 a, depth-1 b, depth-2 c.
_ztui_translate_tree_node() {
  emulate -L zsh
  setopt localoptions
  local spec=$1
  if [[ $spec == *'|'* ]]; then
    print -r -- "$spec"
    return 0
  fi
  local -a parts
  parts=(${(s:/:)spec})
  local i part depth=0
  for part in $parts; do
    [[ -n $part ]] || continue
    print -r -- "$depth|1|$part"
    (( depth++ ))
  done
  return 0
}

_ztui_mode_tree() {
  emulate -L zsh
  setopt localoptions
  _ztui_check_unknown_opts "$@" || return $?
  local -a specs
  if (( $# > 0 )); then
    specs=("$@")
  else
    specs=($ZTUI_PIPE_ITEMS)
  fi
  local -a lines
  local spec
  for spec in $specs; do
    lines+=("${(@f)$(_ztui_translate_tree_node "$spec")}")
  done
  local -a cargs
  cargs=("title=${ZTUI_TITLE:-Tree}")
  cargs+=("nodes=${(F)lines}")
  [[ -n $ZTUI_TIMEOUT ]] && cargs+=("timeout=$ZTUI_TIMEOUT")
  _ztui_widget_ready TreeViewWidget || { _ztui_not_implemented TreeViewWidget; return 1; }
  zobj_new TreeViewWidget ztui_tree "${cargs[@]}" || return 1
  _ztui_apply_theme
  ztui_event_loop ztui_tree
  (( ZTUI_EVENT_STATUS == 130 )) && { zobj_destroy ztui_tree; return 130; }
  local result=$ZTUI_RESULT
  zobj_destroy ztui_tree
  case $result in
    # NOTE: the widget returns the selected node's label only, not its
    # full path; a future TreeViewWidget change is needed for full paths.
    select:*) print -r -- "${result#select:}"; return 0 ;;
    *) return 1 ;;
  esac
}

# _ztui_translate_form_spec <spec> — translate one CLI field spec into the
# widget's `key|type|label|value|opts|min|max|step` line format. Accepts
# the widget's native |-format unchanged, or the shorthand
# key=type:Label[:Value] (types: input, toggle, num).
_ztui_translate_form_spec() {
  emulate -L zsh
  setopt localoptions
  local spec=$1
  if [[ $spec == *'|'* ]]; then
    print -r -- "$spec"
    return 0
  fi
  local key=${spec%%=*} rest=${spec#*=}
  if [[ $key == $spec || $rest != *:* ]]; then
    print -u2 "ztui form: bad field spec [$spec] (want key=type:Label or key|type|label|value|opts|min|max|step)"
    return 1
  fi
  local type=${rest%%:*} rest2=${rest#*:}
  local label=${rest2%%:*} value=
  [[ $rest2 == *:* ]] && value=${rest2#*:}
  case $type in
    input) type=input ;;
    toggle) type=toggle ;;
    num) type=numselect ;;
    *) print -u2 "ztui form: unknown field type [$type] (want input, toggle or num)"; return 1 ;;
  esac
  [[ $type == toggle && -z $value ]] && value=0
  [[ $type == numselect && -z $value ]] && value=0
  print -r -- "$key|$type|$label|$value||||"
  return 0
}

_ztui_mode_form() {
  emulate -L zsh
  setopt localoptions
  _ztui_check_unknown_opts "$@" || return $?
  if (( $# == 0 )); then
    print -u2 "ztui form: no field specs given (usage: ztui form key=type:\"Label\" ...)"
    ztui_help form
    return 2
  fi
  local -a lines
  local spec line
  for spec in "$@"; do
    line=$(_ztui_translate_form_spec "$spec") || return 2
    lines+=("$line")
  done
  local -a cargs
  cargs=("title=${ZTUI_TITLE:-Form}")
  cargs+=("fields=${(F)lines}")
  [[ -n $ZTUI_TIMEOUT ]] && cargs+=("timeout=$ZTUI_TIMEOUT")
  _ztui_widget_ready FormWidget || { _ztui_not_implemented FormWidget; return 1; }
  zobj_new FormWidget ztui_form "${cargs[@]}" || return 1
  _ztui_apply_theme
  ztui_event_loop ztui_form
  (( ZTUI_EVENT_STATUS == 130 )) && { zobj_destroy ztui_form; return 130; }
  local result=$ZTUI_RESULT
  local value
  value=$(zobj_get ztui_form result 2>/dev/null) || value=
  zobj_destroy ztui_form
  case $result in
    ok)
      [[ -n $value ]] && print -r -- "$value"
      return 0
      ;;
    select:*)
      print -r -- "${result#select:}"
      return 0
      ;;
    *) return 1 ;;
  esac
}

_ztui_mode_run() {
  emulate -L zsh
  setopt localoptions
  _ztui_check_unknown_opts "$@" || return $?
  if (( $# == 0 )); then
    print -u2 "ztui run: no .ztui file given"
    ztui_help run
    return 2
  fi
  local file=$1
  if [[ ! -f $file ]]; then
    print -u2 "ztui run: no such file [$file]"
    return 1
  fi
  if (( ${+functions[ztui_dsl_run]} )); then
    ztui_dsl_run "$file"
    return $?
  fi
  print -u2 "ztui: DSL runtime is not implemented yet (Agent D work in progress)"
  return 1
}

_ztui_mode_lint() {
  emulate -L zsh
  setopt localoptions
  _ztui_check_unknown_opts "$@" || return $?
  if (( $# == 0 )); then
    print -u2 "ztui lint: no .ztui file given"
    ztui_help lint
    return 2
  fi
  local file=$1
  if [[ ! -f $file ]]; then
    print -u2 "ztui lint: no such file [$file]"
    return 1
  fi
  if (( ${+functions[ztui_dsl_lint]} )); then
    ztui_dsl_lint "$file"
    return $?
  fi
  print -u2 "ztui: DSL linter is not implemented yet (Agent D work in progress)"
  return 1
}

# --- Entry point -----------------------------------------------------------
# ztui_main [args...] — parse the mode and global flags, then dispatch.
# No arguments prints the styled general help (status 2). --help [mode]
# prints help for that mode (status 2); --version prints the version
# (status 0). Unknown modes print an error plus general help (status 2).
ztui_main() {
  emulate -L zsh
  setopt localoptions
  if (( $# == 0 )); then
    ztui_help
    return 2
  fi
  case $1 in
    --help|-h)
      ztui_help "${2:-}"
      return 2
      ;;
    --version|-V)
      print -r -- "ztui $ZTUI_VERSION (CHAD-ZUI) — pure Zsh TUI framework"
      return 0
      ;;
    --*)
      print -u2 "ztui: unknown option [$1]"
      ztui_help
      return 2
      ;;
  esac
  local mode=$1
  shift
  ZTUI_MODE=$mode
  ztui_router_parse "$@" || { print -u2 "ztui: option parsing failed"; return 2; }
  # The leftovers from option parsing become this function's positionals.
  set -- "${ZTUI_ARGS[@]}"
  if _ztui_has_flag --help; then
    ztui_help "$mode"
    return 2
  fi
  # Pipe ingestion happens before the TUI attaches /dev/tty to stdin,
  # and only for the modes that take their data from a pipe — and only
  # when no positional items were given. Reading an idle stdin here
  # would block forever (a pipe stays open until its producer exits),
  # so modes that do not consume the pipe (confirm, input, ...) never
  # touch it. Gauge reads stdin itself, so it is excluded too.
  case $mode in
    infobox|msgbox|multiselect|choose|radiolist|tree)
      if (( ${#ZTUI_ARGS} == 0 )); then
        ztui_pipe_read
      fi
      ;;
  esac
  case $mode in
    infobox|msgbox) _ztui_mode_msgbox "$@" ;;
    confirm) _ztui_mode_confirm "$@" ;;
    multiselect) _ztui_mode_multiselect "$@" ;;
    choose|radiolist) _ztui_mode_choose "$@" ;;
    input|password) _ztui_mode_input "$@" ;;
    numselect) _ztui_mode_numselect "$@" ;;
    gauge|progress) _ztui_mode_gauge "$@" ;;
    spin) _ztui_mode_spin "$@" ;;
    tree) _ztui_mode_tree "$@" ;;
    form) _ztui_mode_form "$@" ;;
    run) _ztui_mode_run "$@" ;;
    lint) _ztui_mode_lint "$@" ;;
    *)
      # Plugin commands: consult already-registered commands, then load
      # plugins once and consult again, so `ztui <plugin-command>` works
      # out of the box. The function is called with the leftover args.
      if (( ${+functions[ztui_plugin_command_fn]} )); then
        local _pfn
        _pfn=$(ztui_plugin_command_fn "$mode" 2>/dev/null) || _pfn=
        if [[ -z $_pfn ]] && (( ${+functions[ztui_plugin_load_all]} )); then
          ztui_plugin_load_all >/dev/null 2>&1
          _pfn=$(ztui_plugin_command_fn "$mode" 2>/dev/null) || _pfn=
        fi
        if [[ -n $_pfn ]]; then
          "$_pfn" "$@"
          return $?
        fi
      fi
      print -u2 "ztui: unknown mode [$mode]"
      ztui_help
      return 2
      ;;
  esac
}
