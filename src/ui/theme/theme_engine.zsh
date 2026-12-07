# src/ui/theme/theme_engine.zsh — Theme application: presets, roles, zcurses attr.
emulate -L zsh
setopt localoptions

# Role -> "fg/bg" colour pair. fg/bg are zcurses colours: a name
# (red green blue yellow magenta cyan white black default) or an
# integer 0-254.
typeset -gA ZTUI_THEME
# Role -> space-separated zcurses attributes (bold dim reverse underline
# standout blink), empty when the role has none.
typeset -gA ZTUI_THEME_ATTR
# Directory holding preset files (src/ui/theme/presets/<preset>.zsh).
# Set automatically from $ZTUI_ROOT when present; override with
# ztui_theme_register_dir. Searched only by ztui_theme_apply.
typeset -g ZTUI_THEME_DIR=""

# ztui_theme_register_dir <dir> — set the preset search directory.
ztui_theme_register_dir() {
  emulate -L zsh
  setopt localoptions
  ZTUI_THEME_DIR=${1:-}
  return 0
}

# _ztui_theme_preset_file <preset> — print the preset file path, or
# nothing when none of the candidate locations exists.
_ztui_theme_preset_file() {
  emulate -L zsh
  setopt localoptions
  local preset=$1 candidate
  local -a candidates
  [[ -n $ZTUI_THEME_DIR ]] && candidates+=("$ZTUI_THEME_DIR/${preset}.zsh")
  [[ -n ${ZTUI_ROOT:-} ]] && candidates+=("$ZTUI_ROOT/src/ui/theme/presets/${preset}.zsh")
  candidates+=("src/ui/theme/presets/${preset}.zsh")
  candidates+=("${HOME}/.config/ztui/themes/${preset}.zsh")
  for candidate in $candidates; do
    [[ -f $candidate ]] && { print -r -- "$candidate"; return 0; }
  done
  return 1
}

# ztui_theme_apply <preset> — fill ZTUI_THEME / ZTUI_THEME_ATTR from the
# named preset (dialog_classic, tty_monochrome, modern_dark). Each preset
# file defines a function <preset>_theme that populates the assocs; the
# file is sourced on demand when the function is not already defined.
# Unknown preset: warn on stderr, fall back to tty_monochrome, return 1.
ztui_theme_apply() {
  emulate -L zsh
  setopt localoptions
  local preset=${1:-tty_monochrome} file
  if ! (( ${+functions[${preset}_theme]} )); then
    file=$(_ztui_theme_preset_file "$preset")
    if [[ -n $file ]]; then
      source "$file"
    fi
  fi
  if ! (( ${+functions[${preset}_theme]} )); then
    print -u2 -r -- "ztui_theme_apply: unknown preset '$preset', falling back to tty_monochrome"
    preset=tty_monochrome
    if ! (( ${+functions[tty_monochrome_theme]} )); then
      file=$(_ztui_theme_preset_file tty_monochrome)
      [[ -n $file ]] && source "$file"
    fi
    if ! (( ${+functions[tty_monochrome_theme]} )); then
      print -u2 -r -- "ztui_theme_apply: tty_monochrome preset not found"
      return 1
    fi
    ${preset}_theme
    return 1
  fi
  ${preset}_theme
  return 0
}

# ztui_theme_get <role> — print the "fg/bg" pair for a role, falling back
# to the window role when the role is unknown or unset.
ztui_theme_get() {
  emulate -L zsh
  setopt localoptions
  local role=${1:-window} pair
  pair=${ZTUI_THEME[$role]:-}
  [[ -z $pair ]] && pair=${ZTUI_THEME[window]:-default/default}
  print -r -- "$pair"
}

# ztui_theme_set <win> <role> — apply a theme role to a zcurses window
# via `zcurses attr`, including the role's attributes. Unknown roles
# fall back to the window role. Returns 1 when curses is not active.
ztui_theme_set() {
  emulate -L zsh
  setopt localoptions
  local win=${1:-} role=${2:-window} pair attrs
  if ! (( ${ZTUI_CURSES_ACTIVE:-0} )) || ! zmodload -e zsh/curses; then
    print -u2 -r -- "ztui_theme_set: curses is not active"
    return 1
  fi
  pair=$(ztui_theme_get "$role")
  attrs=${ZTUI_THEME_ATTR[$role]:-}
  if [[ -n $attrs ]]; then
    zcurses attr "$win" $=attrs "$pair"
  else
    zcurses attr "$win" "$pair"
  fi
  return 0
}
