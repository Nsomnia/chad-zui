# src/plugins/hook_registry.zsh — Lifecycle/event hook registry (pure Zsh)
emulate -L zsh
setopt localoptions

# Hooks are named lists of functions. Each hook has a global array
# ZTUI_HOOK_<name> holding function names in registration order.
# Known hooks: pre_render post_input on_select on_resize on_validate.
#   pre_render <widget-type> <label>
#   post_input <widget-type> <label> <result>
#   on_select  <widget-type> <label> <value>
#   on_resize  <cols> <lines>
#   on_validate <widget-type> <label> <value>  (any non-zero return vetoes)
# ztui_hook_fire returns 0 unless an on_validate hook returns non-zero.
# Fired results are collected in ZTUI_HOOK_RESULTS ("fn:status" entries).

typeset -g -a ZTUI_HOOK_RESULTS

typeset -g -a ZTUI_HOOK_NAMES=(
  pre_render post_input on_select on_resize on_validate
)

# ztui_hook_known <hook> — return 0 when the hook name is known.
ztui_hook_known() {
  emulate -L zsh
  setopt localoptions
  local h=''
  for h in "${ZTUI_HOOK_NAMES[@]}"; do
    [[ $h == ${1:-} ]] && return 0
  done
  return 1
}

# _ztui_hook_array <hook> — print the global array name for a hook.
_ztui_hook_array() {
  emulate -L zsh
  setopt localoptions
  print -r -- "ZTUI_HOOK_${1:-}"
}

# ztui_hook_register <hook> <function> — append a function to a hook.
# Unknown hooks are accepted (plugins may define their own) but a
# warning goes to stderr. Returns 1 when the function does not exist.
ztui_hook_register() {
  emulate -L zsh
  setopt localoptions
  local hook=${1:-} fn=${2:-}
  if [[ -z $hook || -z $fn ]]; then
    print -u2 -- "ztui: ztui_hook_register needs <hook> <function>"
    return 1
  fi
  if ! (( $+functions[$fn] )); then
    print -u2 -- "ztui: cannot register hook '$hook': function '$fn' does not exist"
    return 1
  fi
  if ! ztui_hook_known "$hook"; then
    print -u2 -- "ztui: warning: registering unknown hook '$hook'"
  fi
  local arr="ZTUI_HOOK_${hook}"
  if ! (( $+parameters[$arr] )); then
    typeset -g -a "$arr"
  fi
  local -a current=()
  current=( "${(@P)arr}" )
  local f=''
  for f in "${current[@]}"; do
    [[ $f == $fn ]] && return 0
  done
  eval "${arr}+=( \"\$fn\" )"
  return 0
}

# ztui_hook_unregister <hook> <function> — remove a function from a hook.
ztui_hook_unregister() {
  emulate -L zsh
  setopt localoptions
  local hook=${1:-} fn=${2:-}
  local arr="ZTUI_HOOK_${hook}"
  (( $+parameters[$arr] )) || return 1
  local -a current=() kept=()
  current=( "${(@P)arr}" )
  kept=()
  local f=''
  for f in "${current[@]}"; do
    [[ $f != $fn ]] && kept+=( "$f" )
  done
  eval "${arr}=( \"\${kept[@]}\" )"
  return 0
}

# ztui_hook_list [hook] — print registered functions, one per line
# ("hook: function"); with no hook, list every hook.
ztui_hook_list() {
  emulate -L zsh
  setopt localoptions
  local -a hooks=()
  if [[ -n ${1:-} ]]; then
    hooks=( "$1" )
  else
    hooks=( "${ZTUI_HOOK_NAMES[@]}" )
  fi
  local hook='' arr='' f=''
  local -a current=()
  for hook in "${hooks[@]}"; do
    arr="ZTUI_HOOK_${hook}"
    (( $+parameters[$arr] )) || continue
    current=( "${(@P)arr}" )
    for f in "${current[@]}"; do
      print -r -- "$hook: $f"
    done
  done
}

# ztui_hook_fire <hook> [args...] — call each registered function with
# the given args, in registration order. Results go to ZTUI_HOOK_RESULTS.
ztui_hook_fire() {
  emulate -L zsh
  setopt localoptions
  local hook=${1:-}
  shift
  ZTUI_HOOK_RESULTS=()
  local arr="ZTUI_HOOK_${hook}"
  (( $+parameters[$arr] )) || return 0
  local -a current=()
  current=( "${(@P)arr}" )
  local f='' rc=0 overall=0
  for f in "${current[@]}"; do
    if (( $+functions[$f] )); then
      "$f" "$@"
      rc=$?
    else
      print -u2 -- "ztui: hook '$hook' function '$f' no longer exists, skipping"
      rc=1
    fi
    ZTUI_HOOK_RESULTS+=( "$f:$rc" )
    if [[ $hook == on_validate ]] && (( rc != 0 )); then
      overall=1
    fi
  done
  return $overall
}
