# src/plugins/plugin_manager.zsh — Discovers, validates and loads plugins (pure Zsh)
emulate -L zsh
setopt localoptions

# Plugins live in ~/.config/ztui/plugins/<name>/ and ./plugins/<name>/.
# Each plugin directory must contain either manifest.zsh (zsh code that
# sets the ZTUI_PLUGIN_MANIFEST assoc) or plugin.ztui (a `plugin "name"
# { ... }` block, parsed by the DSL parser). An optional init.zsh is
# sourced after the manifest, and widgets/<Class>.zsh files are sourced
# so the plugin's widget classes exist before registration.
# Loaded plugin names are tracked in ZTUI_PLUGINS_LOADED; discovery
# results in ZTUI_PLUGINS (directories). Validation errors go to
# ZTUI_PLUGIN_ERRORS. Loading runs plugin code with full privileges:
# only load plugins you trust.
# Depends on src/plugins/hook_registry.zsh and src/plugins/plugin_api.zsh
# (sourced automatically when possible) and the DSL parser for
# plugin.ztui manifests.

typeset -g -a ZTUI_PLUGINS ZTUI_PLUGINS_LOADED ZTUI_PLUGIN_ERRORS
typeset -g -A ZTUI_PLUGIN_MANIFEST

# _ztui_plugin_ensure_deps — source hook registry / plugin api / parser.
_ztui_plugin_ensure_deps() {
  emulate -L zsh
  setopt localoptions
  local here=${(%):-%x}
  local dir=${here:h}
  if [[ -r $dir/hook_registry.zsh ]]; then source "$dir/hook_registry.zsh"; fi
  if [[ -r $dir/plugin_api.zsh ]]; then source "$dir/plugin_api.zsh"; fi
  if [[ -r $dir/../dsl/parser.zsh ]]; then source "$dir/../dsl/parser.zsh"; fi
  if [[ -n $ZTUI_ROOT ]]; then
    [[ -r $ZTUI_ROOT/src/plugins/hook_registry.zsh ]] && source "$ZTUI_ROOT/src/plugins/hook_registry.zsh"
    [[ -r $ZTUI_ROOT/src/plugins/plugin_api.zsh ]] && source "$ZTUI_ROOT/src/plugins/plugin_api.zsh"
    [[ -r $ZTUI_ROOT/src/dsl/parser.zsh ]] && source "$ZTUI_ROOT/src/dsl/parser.zsh"
  fi
  return 0
}

# ztui_plugin_dirs — print the plugin search directories, one per line.
ztui_plugin_dirs() {
  emulate -L zsh
  setopt localoptions
  print -r -- "${HOME}/.config/ztui/plugins"
  print -r -- "./plugins"
  [[ -n ${ZTUI_PLUGIN_DIR:-} ]] && print -r -- "$ZTUI_PLUGIN_DIR"
}

# ztui_plugin_discover — fill ZTUI_PLUGINS with plugin directories found
# in the search paths (a directory counts when it has manifest.zsh or
# plugin.ztui). Returns 0; an empty result is not an error.
ztui_plugin_discover() {
  emulate -L zsh
  setopt localoptions
  ZTUI_PLUGINS=()
  local base='' dir=''
  local -a bases=()
  bases=( "${(@f)$(ztui_plugin_dirs)}" )
  for base in "${bases[@]}"; do
    [[ -d $base ]] || continue
    for dir in "$base"/*/(N); do
      [[ -d $dir ]] || continue
      dir=${dir%/}
      if [[ -r $dir/manifest.zsh || -r $dir/plugin.ztui ]]; then
        ZTUI_PLUGINS+=( "$dir" )
      fi
    done
  done
  return 0
}

# _ztui_plugin_read_manifest <dir> — populate ZTUI_PLUGIN_MANIFEST from
# the plugin's manifest.zsh or plugin.ztui. Returns 0 on success.
_ztui_plugin_read_manifest() {
  emulate -L zsh
  setopt localoptions
  local dir=${1:-}
  ZTUI_PLUGIN_MANIFEST=()
  if [[ -r $dir/manifest.zsh ]]; then
    # manifest.zsh sets ZTUI_PLUGIN_MANIFEST itself.
    source "$dir/manifest.zsh"
    return 0
  fi
  if [[ -r $dir/plugin.ztui ]]; then
    if ! (( $+functions[ztui_dsl_parse] )); then
      ZTUI_PLUGIN_ERRORS+=( "0: plugin '$dir' uses plugin.ztui but the DSL parser is not loaded" )
      return 1
    fi
    if ! ztui_dsl_parse "$dir/plugin.ztui"; then
      local e=''
      for e in "${ZTUI_DSL_ERRORS[@]}"; do
        ZTUI_PLUGIN_ERRORS+=( "$e" )
      done
      return 1
    fi
    if (( ${ZTUI_DSL_AST[plugin_count]:-0} == 0 )); then
      ZTUI_PLUGIN_ERRORS+=( "0: plugin '$dir' has no plugin block in plugin.ztui" )
      return 1
    fi
    ZTUI_PLUGIN_MANIFEST[name]=${ZTUI_DSL_AST[plugin:1:name]}
    local -i k=0 pcount=${ZTUI_DSL_AST[plugin:1:prop_count]:-0}
    for (( k = 1; k <= pcount; k++ )); do
      ZTUI_PLUGIN_MANIFEST[${ZTUI_DSL_AST[plugin:1:prop:$k:key]}]=${ZTUI_DSL_AST[plugin:1:prop:$k:value]}
    done
    return 0
  fi
  ZTUI_PLUGIN_ERRORS+=( "0: plugin '$dir' has neither manifest.zsh nor plugin.ztui" )
  return 1
}

# ztui_plugin_validate <dir> — validate a plugin directory without
# loading it. Errors go to ZTUI_PLUGIN_ERRORS; returns 0 when valid.
# Checks: manifest present and readable, name present and well-formed,
# version present and SemVer-shaped, declared hooks known, declared
# commands well-formed, declared widget files exist.
ztui_plugin_validate() {
  emulate -L zsh
  setopt localoptions
  zmodload zsh/pcre 2>/dev/null
  local dir=${1:-}
  ZTUI_PLUGIN_ERRORS=()
  if [[ -z $dir || ! -d $dir ]]; then
    ZTUI_PLUGIN_ERRORS+=( "0: plugin directory '$dir' does not exist" )
    return 1
  fi
  _ztui_plugin_read_manifest "$dir" || return 1
  local name=${ZTUI_PLUGIN_MANIFEST[name]:-}
  local version=${ZTUI_PLUGIN_MANIFEST[version]:-}
  if [[ -z $name ]]; then
    ZTUI_PLUGIN_ERRORS+=( "0: plugin '$dir' manifest has no name" )
  elif ! [[ $name =~ '^[A-Za-z0-9][A-Za-z0-9_-]*$' ]]; then
    ZTUI_PLUGIN_ERRORS+=( "0: plugin '$dir' has an invalid name '$name'" )
  fi
  if [[ -z $version ]]; then
    ZTUI_PLUGIN_ERRORS+=( "0: plugin '$dir' manifest has no version" )
  elif ! [[ $version =~ '^[0-9]+\.[0-9]+\.[0-9]+$' ]]; then
    ZTUI_PLUGIN_ERRORS+=( "0: plugin '$dir' has a non-SemVer version '$version'" )
  fi
  local hooks=${ZTUI_PLUGIN_MANIFEST[hooks]:-}
  if [[ -n $hooks ]]; then
    # Hooks are comma-separated; surrounding spaces are trimmed below.
    local -a hook_list=()
    hook_list=( "${(@s:,:)hooks}" )
    local h=''
    for h in "${hook_list[@]}"; do
      h=${h## }
      h=${h%% }
      [[ -z $h ]] && continue
      if (( $+functions[ztui_hook_known] )); then
        ztui_hook_known "$h" || ZTUI_PLUGIN_ERRORS+=( "0: plugin '$dir' declares unknown hook '$h'" )
      fi
    done
  fi
  local commands=${ZTUI_PLUGIN_MANIFEST[commands]:-}
  if [[ -n $commands ]]; then
    local -a cmd_list=()
    cmd_list=( "${(@s:,:)commands}" )
    local c=''
    for c in "${cmd_list[@]}"; do
      c=${c## }
      c=${c%% }
      [[ -z $c ]] && continue
      [[ $c =~ '^[A-Za-z][A-Za-z0-9_-]*$' ]] || ZTUI_PLUGIN_ERRORS+=( "0: plugin '$dir' declares an invalid command name '$c'" )
    done
  fi
  local widgets=${ZTUI_PLUGIN_MANIFEST[widgets]:-}
  if [[ -n $widgets ]]; then
    local -a w_list=()
    w_list=( "${(@s:,:)widgets}" )
    local w=''
    for w in "${w_list[@]}"; do
      w=${w## }
      w=${w%% }
      [[ -z $w ]] && continue
      if [[ ! -r $dir/widgets/$w.zsh && -z ${ZTUI_PLUGIN_WIDGETS[$w]:-} ]]; then
        ZTUI_PLUGIN_ERRORS+=( "0: plugin '$dir' declares widget '$w' but widgets/$w.zsh does not exist" )
      fi
    done
  fi
  (( ${#ZTUI_PLUGIN_ERRORS} == 0 ))
}

# ztui_plugin_load <dir> — validate, then load a plugin: source its
# widget files and init.zsh, register its hooks/commands/themes from
# the manifest, and record it in ZTUI_PLUGINS_LOADED. Returns 0 on
# success; on failure ZTUI_PLUGIN_ERRORS explains why.
ztui_plugin_load() {
  emulate -L zsh
  setopt localoptions
  local dir=${1:-}
  _ztui_plugin_ensure_deps
  ztui_plugin_validate "$dir" || return 1
  local name=${ZTUI_PLUGIN_MANIFEST[name]}
  local -i i=0
  for (( i = 1; i <= ${#ZTUI_PLUGINS_LOADED}; i++ )); do
    if [[ ${ZTUI_PLUGINS_LOADED[$i]} == $name ]]; then
      return 0
    fi
  done
  local prev_current=$ZTUI_PLUGIN_CURRENT
  ZTUI_PLUGIN_CURRENT=$name
  # Widget files first so classes exist when init registers them.
  local wf=''
  for wf in "$dir"/widgets/*.zsh(N); do
    [[ -r $wf ]] && source "$wf"
  done
  # Manifest-declared hooks/commands/themes are registered by the
  # plugin's init.zsh; if there is no init, register what the manifest
  # can express directly (themes only — hooks/commands need code).
  local themes=${ZTUI_PLUGIN_MANIFEST[themes]:-}
  if [[ -n $themes && $+functions[ztui_plugin_register_theme] ]]; then
    local -a t_list=()
    t_list=( "${(@s:,:)themes}" )
    local t=''
    for t in "${t_list[@]}"; do
      t=${t## }
      t=${t%% }
      [[ -z $t ]] && continue
      [[ -r $dir/themes/$t.zsh ]] && ztui_plugin_register_theme "$t" "$dir/themes/$t.zsh"
    done
  fi
  if [[ -r $dir/init.zsh ]]; then
    source "$dir/init.zsh"
  fi
  ZTUI_PLUGIN_CURRENT=$prev_current
  ZTUI_PLUGINS_LOADED+=( "$name" )
  return 0
}

# ztui_plugin_load_all — discover and load every plugin found.
ztui_plugin_load_all() {
  emulate -L zsh
  setopt localoptions
  ztui_plugin_discover
  local dir=''
  local -i bad=0
  for dir in "${ZTUI_PLUGINS[@]}"; do
    if ! ztui_plugin_load "$dir"; then
      print -u2 -- "ztui: failed to load plugin '$dir': ${ZTUI_PLUGIN_ERRORS[*]}"
      bad=1
    fi
  done
  return $bad
}

# ztui_plugin_list — print one line per discovered plugin ("name (dir)").
ztui_plugin_list() {
  emulate -L zsh
  setopt localoptions
  ztui_plugin_discover
  local dir=''
  for dir in "${ZTUI_PLUGINS[@]}"; do
    local name=${dir##*/}
    print -r -- "$name ($dir)"
  done
}

# ztui_plugin_loaded <name> — return 0 when a plugin is loaded.
ztui_plugin_loaded() {
  emulate -L zsh
  setopt localoptions
  local -i i=0
  for (( i = 1; i <= ${#ZTUI_PLUGINS_LOADED}; i++ )); do
    [[ ${ZTUI_PLUGINS_LOADED[$i]} == ${1:-} ]] && return 0
  done
  return 1
}
