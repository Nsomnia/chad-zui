# src/core/class_system.zsh — Pure-Zsh OOP "class" engine (new, call, get, set, destroy)
emulate -L zsh
setopt localoptions

# Result of the most recent zobj_call dispatch. Widget handle_key methods
# set this to one of: ok | cancel | select:<value> | none | quit.
typeset -g ZOBJ_RESULT=

# _zobj_valid_id <name> — true when <name> is safe to interpolate into an
# eval'd parameter reference (letters, digits, underscore only). Uses
# =~ (ERE/PCRE) rather than a glob: '#' repetition in globs needs
# extended_glob, which emulate -L turns off inside this function.
_zobj_valid_id() {
  emulate -L zsh
  setopt localoptions
  [[ -n $1 && $1 =~ ^[A-Za-z0-9_]+$ ]]
}

# zobj_exists <id> — true when the instance assoc __ZOBJ_<id> exists.
zobj_exists() {
  emulate -L zsh
  setopt localoptions
  local id=$1
  _zobj_valid_id "$id" || return 1
  eval "(( \${+__ZOBJ_${id}} ))"
}

# zobj_new <class> <id> [args...] — create instance assoc __ZOBJ_<id> with
# class=<class> (and id=<id>), then call <Class>_constructor <id> [args...]
# when it exists. Returns the constructor's status, or 0.
zobj_new() {
  emulate -L zsh
  setopt localoptions
  if (( $# < 2 )); then
    print -u2 "zobj_new: usage: zobj_new <class> <id> [args...]"
    return 2
  fi
  local class=$1 id=$2
  shift 2
  _zobj_valid_id "$id" || { print -u2 "zobj_new: invalid id [$id]"; return 2; }
  _zobj_valid_id "$class" || { print -u2 "zobj_new: invalid class [$class]"; return 2; }
  if zobj_exists "$id"; then
    print -u2 "zobj_new: instance [$id] already exists"
    return 1
  fi
  typeset -gA "__ZOBJ_${id}"
  zobj_set "$id" class "$class" || return 1
  zobj_set "$id" id "$id" || return 1
  local fn="${class}_constructor"
  if (( ${+functions[$fn]} )); then
    "$fn" "$id" "$@"
    return $?
  fi
  return 0
}

# zobj_call <id> <method> [args...] — dispatch to <Class>_<method> <id>
# [args...]. Falls back to BaseWidget_<method> when the class does not
# define the method (single inheritance: every widget extends BaseWidget).
# The method's result string is in global ZOBJ_RESULT; the return status
# is the method's return code (127 when no implementation exists).
zobj_call() {
  emulate -L zsh
  setopt localoptions
  if (( $# < 2 )); then
    print -u2 "zobj_call: usage: zobj_call <id> <method> [args...]"
    return 2
  fi
  local id=$1 method=$2
  shift 2
  local class
  class=$(zobj_get "$id" class 2>/dev/null) || return 1
  local fn="${class}_${method}"
  if (( ! ${+functions[$fn]} )) && [[ $class != BaseWidget ]]; then
    fn="BaseWidget_${method}"
  fi
  if (( ! ${+functions[$fn]} )); then
    print -u2 "zobj_call: no method [$method] for class [$class] (id [$id])"
    ZOBJ_RESULT=
    return 127
  fi
  ZOBJ_RESULT=
  "$fn" "$id" "$@"
  return $?
}

# zobj_get <id> <key> — print the value of a property. Returns 1 (and
# prints nothing) when the instance or the key does not exist.
zobj_get() {
  emulate -L zsh
  setopt localoptions
  if (( $# < 2 )); then
    print -u2 "zobj_get: usage: zobj_get <id> <key>"
    return 2
  fi
  local id=$1 key=$2
  _zobj_valid_id "$id" || return 1
  _zobj_valid_id "$key" || return 1
  zobj_exists "$id" || return 1
  eval "(( \${+__ZOBJ_${id}[$key]} ))" || return 1
  eval "print -r -- \"\${__ZOBJ_${id}[$key]}\""
}

# zobj_set <id> <key> <value> — set a property (creates the key when new).
zobj_set() {
  emulate -L zsh
  setopt localoptions
  if (( $# < 3 )); then
    print -u2 "zobj_set: usage: zobj_set <id> <key> <value>"
    return 2
  fi
  local id=$1 key=$2 value=$3
  _zobj_valid_id "$id" || return 1
  _zobj_valid_id "$key" || return 1
  zobj_exists "$id" || { print -u2 "zobj_set: no instance [$id]"; return 1; }
  local qv=${(q)value}
  eval "__ZOBJ_${id}[$key]=$qv"
}

# zobj_destroy <id> — call <Class>_destructor <id> when it exists, then
# remove the instance assoc.
zobj_destroy() {
  emulate -L zsh
  setopt localoptions
  if (( $# < 1 )); then
    print -u2 "zobj_destroy: usage: zobj_destroy <id>"
    return 2
  fi
  local id=$1
  zobj_exists "$id" || return 1
  local class
  class=$(zobj_get "$id" class 2>/dev/null)
  if [[ -n $class ]]; then
    local fn="${class}_destructor"
    (( ${+functions[$fn]} )) && "$fn" "$id"
  fi
  eval "unset \"__ZOBJ_${id}\""
}
