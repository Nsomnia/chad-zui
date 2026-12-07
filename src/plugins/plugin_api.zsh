# src/plugins/plugin_api.zsh — Public SDK for plugin authors (pure Zsh)
emulate -L zsh
setopt localoptions

# API version plugins can require: ztui_plugin_require ztui-api 1
typeset -g ZTUI_PLUGIN_API_VERSION=1

# Registries (global assocs, name -> function or file).
typeset -g -A ZTUI_PLUGIN_WIDGETS ZTUI_PLUGIN_COMMANDS ZTUI_PLUGIN_THEMES
# Per-plugin configuration set via ztui_plugin_set.
typeset -g -A ZTUI_PLUGIN_CONFIG
# Name of the plugin currently being loaded (set by plugin_manager).
typeset -g ZTUI_PLUGIN_CURRENT=''

# ztui_plugin_version — print the plugin API version.
ztui_plugin_version() {
  emulate -L zsh
  setopt localoptions
  print -r -- "$ZTUI_PLUGIN_API_VERSION"
}

# ztui_plugin_log <message> — log a plugin message to stderr, tagged
# with the current plugin name when one is being loaded.
ztui_plugin_log() {
  emulate -L zsh
  setopt localoptions
  if [[ -n $ZTUI_PLUGIN_CURRENT ]]; then
    print -u2 -- "ztui [$ZTUI_PLUGIN_CURRENT]: $*"
  else
    print -u2 -- "ztui: $*"
  fi
}

# ztui_plugin_require <feature> [version] — return 0 when a feature is
# available (ztui-api, hooks, widgets, dsl, plugins), 1 otherwise.
ztui_plugin_require() {
  emulate -L zsh
  setopt localoptions
  local feature=${1:-} want=${2:-0}
  case $feature in
    ztui-api)
      (( ZTUI_PLUGIN_API_VERSION >= want ))
      ;;
    hooks) (( $+functions[ztui_hook_register] )) ;;
    widgets) (( $+functions[zobj_new] )) ;;
    dsl) (( $+functions[ztui_dsl_parse] )) ;;
    plugins) (( $+functions[ztui_plugin_load] )) ;;
    *) return 1 ;;
  esac
}

# ztui_plugin_register_widget <name> <class> — register a widget class
# (e.g. MyWidget) that a plugin provides. The class must already be
# defined (its <Class>_constructor must exist).
ztui_plugin_register_widget() {
  emulate -L zsh
  setopt localoptions
  local name=${1:-} class=${2:-}
  if [[ -z $name || -z $class ]]; then
    print -u2 -- "ztui: ztui_plugin_register_widget needs <name> <class>"
    return 1
  fi
  if ! (( $+functions[${class}_constructor] )); then
    print -u2 -- "ztui: cannot register widget '$name': class '$class' has no ${class}_constructor"
    return 1
  fi
  ZTUI_PLUGIN_WIDGETS[$name]=$class
  return 0
}

# ztui_plugin_register_command <name> <function> — register a new CLI
# subcommand. The function is called as: <function> [args...].
ztui_plugin_register_command() {
  emulate -L zsh
  setopt localoptions
  local name=${1:-} fn=${2:-}
  if [[ -z $name || -z $fn ]]; then
    print -u2 -- "ztui: ztui_plugin_register_command needs <name> <function>"
    return 1
  fi
  if ! [[ $name =~ '^[A-Za-z][A-Za-z0-9_-]*$' ]]; then
    print -u2 -- "ztui: invalid command name '$name'"
    return 1
  fi
  if ! (( $+functions[$fn] )); then
    print -u2 -- "ztui: cannot register command '$name': function '$fn' does not exist"
    return 1
  fi
  ZTUI_PLUGIN_COMMANDS[$name]=$fn
  return 0
}

# ztui_plugin_register_hook <hook> <function> — register a hook handler
# (thin wrapper over the hook registry).
ztui_plugin_register_hook() {
  emulate -L zsh
  setopt localoptions
  if ! (( $+functions[ztui_hook_register] )); then
    print -u2 -- "ztui: hook registry is not loaded"
    return 1
  fi
  ztui_hook_register "$1" "$2"
}

# ztui_plugin_register_theme <name> <preset-file> — register a theme
# preset. The file must exist and define <name>_theme when sourced.
ztui_plugin_register_theme() {
  emulate -L zsh
  setopt localoptions
  local name=${1:-} file=${2:-}
  if [[ -z $name || -z $file ]]; then
    print -u2 -- "ztui: ztui_plugin_register_theme needs <name> <preset-file>"
    return 1
  fi
  if [[ ! -r $file ]]; then
    print -u2 -- "ztui: cannot register theme '$name': file '$file' is not readable"
    return 1
  fi
  ZTUI_PLUGIN_THEMES[$name]=$file
  return 0
}

# ztui_plugin_set <key> <value> — per-plugin configuration, namespaced
# by the plugin currently being loaded (call it from init.zsh).
# ztui_plugin_get <plugin> <key> — read a plugin's configuration by
# name; with one argument it reads the currently loading plugin's key.
ztui_plugin_set() {
  emulate -L zsh
  setopt localoptions
  local key=${1:-} value=${2:-}
  if [[ -z $key ]]; then
    print -u2 -- "ztui: ztui_plugin_set needs <key> <value>"
    return 1
  fi
  ZTUI_PLUGIN_CONFIG[${ZTUI_PLUGIN_CURRENT:-global}:$key]=$value
  return 0
}

ztui_plugin_get() {
  emulate -L zsh
  setopt localoptions
  local plugin='' key=''
  if (( $# >= 2 )); then
    plugin=$1
    key=$2
  else
    plugin=${ZTUI_PLUGIN_CURRENT:-global}
    key=${1:-}
  fi
  print -r -- "${ZTUI_PLUGIN_CONFIG[${plugin}:$key]:-}"
}

# ztui_plugin_widget_class <name> — print the class for a registered
# widget name, or return 1 when unknown.
ztui_plugin_widget_class() {
  emulate -L zsh
  setopt localoptions
  if [[ -n ${ZTUI_PLUGIN_WIDGETS[$1]:-} ]]; then
    print -r -- "${ZTUI_PLUGIN_WIDGETS[$1]}"
    return 0
  fi
  return 1
}

# ztui_plugin_command_fn <name> — print the function for a registered
# CLI subcommand, or return 1 when unknown.
ztui_plugin_command_fn() {
  emulate -L zsh
  setopt localoptions
  if [[ -n ${ZTUI_PLUGIN_COMMANDS[$1]:-} ]]; then
    print -r -- "${ZTUI_PLUGIN_COMMANDS[$1]}"
    return 0
  fi
  return 1
}
