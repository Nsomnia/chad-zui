# src/ui/widgets/base_widget.zsh — BaseWidget: geometry, border/title rendering, shared widget helpers.
emulate -L zsh
setopt localoptions

# Shared state. ZOBJ_RESULT is the per-call result channel used by every
# widget handle_key (ok / cancel / select:<value> / none / quit).
typeset -g ZOBJ_RESULT=none
# Remaining positional args after ztui_widget_args parses key=value pairs.
typeset -ga ZTUI_WIDGET_REST
# Result of ztui_widget_split_bar / ztui_widget_split_lines.
typeset -ga ZTUI_WIDGET_SPLIT

# ztui_widget_split_bar <string> / ztui_widget_split_lines <string>
# Split into the global array ZTUI_WIDGET_SPLIT, KEEPING empty fields.
# Needed because zsh's ${(s:sep:)...} and ${(f)...} splits silently drop
# empty fields (e.g. "a||b" splits to (a b), shifting every later field
# left by one) — fatal for '|'-delimited records with empty columns.
ztui_widget_split_bar() {
  emulate -L zsh
  setopt localoptions
  local rest=$1
  ZTUI_WIDGET_SPLIT=()
  while [[ $rest == *'|'* ]]; do
    ZTUI_WIDGET_SPLIT+=("${rest%%|*}")
    rest=${rest#*|}
  done
  ZTUI_WIDGET_SPLIT+=("$rest")
  return 0
}

ztui_widget_split_lines() {
  emulate -L zsh
  setopt localoptions
  local rest=$1
  ZTUI_WIDGET_SPLIT=()
  while [[ $rest == *$'\n'* ]]; do
    ZTUI_WIDGET_SPLIT+=("${rest%%$'\n'*}")
    rest=${rest#*$'\n'}
  done
  # A trailing newline does not start a phantom extra line.
  if [[ -n $rest || ${#ZTUI_WIDGET_SPLIT} == 0 ]]; then
    ZTUI_WIDGET_SPLIT+=("$rest")
  fi
  return 0
}

# ztui_widget_args <id> [args...]
# Parses key=value pairs into widget props via zobj_set; anything else is
# collected (in order) into the global array ZTUI_WIDGET_REST.
ztui_widget_args() {
  emulate -L zsh
  setopt localoptions
  local id=$1
  shift
  ZTUI_WIDGET_REST=()
  local a k v
  for a in "$@"; do
    case $a in
      *=*)
        k=${a%%=*}
        v=${a#*=}
        zobj_set $id $k "$v"
        ;;
      *)
        ZTUI_WIDGET_REST+=("$a")
        ;;
    esac
  done
}

# ztui_widget_cols / ztui_widget_lines — viewport size, preferring the
# Agent B globals ZTUI_COLS/ZTUI_LINES, else $COLUMNS/$LINES, else 80x24.
ztui_widget_cols() {
  emulate -L zsh
  setopt localoptions
  if (( ${+ZTUI_COLS} )) && [[ $ZTUI_COLS == <-> ]] && (( ZTUI_COLS > 0 )); then
    print -r -- $ZTUI_COLS
  else
    print -r -- ${COLUMNS:-80}
  fi
}

ztui_widget_lines() {
  emulate -L zsh
  setopt localoptions
  if (( ${+ZTUI_LINES} )) && [[ $ZTUI_LINES == <-> ]] && (( ZTUI_LINES > 0 )); then
    print -r -- $ZTUI_LINES
  else
    print -r -- ${LINES:-24}
  fi
}

# ztui_widget_utf8 — returns 0 when the locale looks UTF-8 (LC_ALL, else
# LC_CTYPE, else LANG). Under a POSIX/C locale, ncurses cannot emit
# multibyte box-drawing characters, so widgets must fall back to ASCII.
ztui_widget_utf8() {
  emulate -L zsh
  setopt localoptions
  local ctype=${LC_ALL:-${LC_CTYPE:-${LANG:-}}}
  [[ ${(L)ctype} == *utf-8* || ${(L)ctype} == *utf8* ]]
}

# ztui_widget_role <win> <role>
# Applies a theme role to a window via ztui_theme_set when available;
# otherwise falls back to plain zcurses attributes. Never fails loudly:
# rendering must stay silent when curses is not active (headless use).
ztui_widget_role() {
  emulate -L zsh
  setopt localoptions
  local win=$1 role=$2
  (( ${+builtins[zcurses]} )) || return 0
  if (( ${+functions[ztui_theme_set]} )); then
    ztui_theme_set $win $role 2>/dev/null && return 0
  fi
  case $role in
    title)        zcurses attr $win bold 2>/dev/null ;;
    button_focus) zcurses attr $win reverse 2>/dev/null ;;
    selected)     zcurses attr $win reverse 2>/dev/null ;;
    gauge_fill)   zcurses attr $win reverse 2>/dev/null ;;
    dim)          zcurses attr $win dim 2>/dev/null ;;
    button)       zcurses attr $win -reverse -bold 2>/dev/null ;;
    *)            ;;
  esac
  return 0
}

# ztui_widget_box <win> <y> <x> <h> <w>
# Draws a bordered rectangle inside window $win. Unicode box-drawing
# characters by default; ASCII (+ - |) when ZTUI_COLOR_MODE is mono.
ztui_widget_box() {
  emulate -L zsh
  setopt localoptions
  local win=$1 y=$2 x=$3 h=$4 w=$5
  (( ${+builtins[zcurses]} )) || return 0
  (( h >= 2 && w >= 2 )) || return 0
  local tl tr bl br hz vt line
  integer i j
  if [[ ${ZTUI_COLOR_MODE:-} == mono ]] || ! ztui_widget_utf8; then
    tl=+; tr=+; bl=+; br=+; hz=-; vt='|'
  else
    tl='┌'; tr='┐'; bl='└'; br='┘'; hz='─'; vt='│'
  fi
  line=$tl
  for (( j = 1; j <= w - 2; j++ )); do line+=$hz; done
  line+=$tr
  zcurses move $win $y $x 2>/dev/null || return 0
  zcurses string $win "$line" 2>/dev/null
  for (( i = 1; i <= h - 2; i++ )); do
    zcurses move $win $(( y + i )) $x 2>/dev/null || continue
    zcurses string $win "$vt" 2>/dev/null
    zcurses move $win $(( y + i )) $(( x + w - 1 )) 2>/dev/null || continue
    zcurses string $win "$vt" 2>/dev/null
  done
  line=$bl
  for (( j = 1; j <= w - 2; j++ )); do line+=$hz; done
  line+=$br
  zcurses move $win $(( y + h - 1 )) $x 2>/dev/null || return 0
  zcurses string $win "$line" 2>/dev/null
  return 0
}

# ztui_widget_text <win> <y> <x> <text> — move + string, silent when headless.
ztui_widget_text() {
  emulate -L zsh
  setopt localoptions
  local win=$1 y=$2 x=$3 text=$4
  (( ${+builtins[zcurses]} )) || return 0
  zcurses move $win $y $x 2>/dev/null || return 0
  zcurses string $win "$text" 2>/dev/null
  return 0
}

# BaseWidget_constructor <id> [key=value ...]
# Props: x y w h title pref_w pref_h. w/h of 0 mean "measure me".
BaseWidget_constructor() {
  emulate -L zsh
  setopt localoptions
  local id=$1
  shift
  zobj_set $id x 0
  zobj_set $id y 0
  zobj_set $id w 0
  zobj_set $id h 0
  zobj_set $id title ""
  zobj_set $id pref_w 0
  zobj_set $id pref_h 0
  ztui_widget_args $id "$@"
  ZOBJ_RESULT=none
  return 0
}

# BaseWidget_measure <id> — default size from pref_w/pref_h, else 60x20,
# clamped inside the viewport (minimum 10x3).
BaseWidget_measure() {
  emulate -L zsh
  setopt localoptions
  local id=$1
  integer cols lines w h
  cols=$(ztui_widget_cols)
  lines=$(ztui_widget_lines)
  local pw=$(zobj_get $id pref_w) ph=$(zobj_get $id pref_h)
  if [[ $pw == <-> ]] && (( pw > 0 )); then w=$pw; else w=60; fi
  if [[ $ph == <-> ]] && (( ph > 0 )); then h=$ph; else h=20; fi
  (( w > cols - 4 )) && w=$(( cols - 4 ))
  (( w < 10 )) && w=10
  (( h > lines - 2 )) && h=$(( lines - 2 ))
  (( h < 3 )) && h=3
  zobj_set $id w $w
  zobj_set $id h $h
  return 0
}

# BaseWidget_layout <id> — measure if needed, then centre the box via
# ztui_box_center (Agent B) or arithmetic, and clamp it into the viewport.
BaseWidget_layout() {
  emulate -L zsh
  setopt localoptions
  local id=$1
  integer w h y x cols lines
  w=$(zobj_get $id w)
  h=$(zobj_get $id h)
  if (( w == 0 || h == 0 )); then
    local class=$(zobj_get $id class)
    local mfn="${class}_measure"
    if (( ${+functions[$mfn]} )); then
      zobj_call $id measure
    else
      BaseWidget_measure $id
    fi
    w=$(zobj_get $id w)
    h=$(zobj_get $id h)
  fi
  cols=$(ztui_widget_cols)
  lines=$(ztui_widget_lines)
  if (( ${+functions[ztui_box_center]} )); then
    local -a c
    c=(${(ps: :)$(ztui_box_center $w $h)})
    y=$c[1]
    x=$c[2]
  else
    y=$(( (lines - h) / 2 ))
    x=$(( (cols - w) / 2 ))
  fi
  if (( ${+functions[ztui_box_clamp]} )); then
    local -a c
    c=(${(ps: :)$(ztui_box_clamp $y $x $h $w)})
    y=$c[1]; x=$c[2]; h=$c[3]; w=$c[4]
  else
    (( y < 0 )) && y=0
    (( x < 0 )) && x=0
    (( y + h > lines )) && h=$(( lines - y ))
    (( x + w > cols )) && w=$(( cols - x ))
  fi
  zobj_set $id y $y
  zobj_set $id x $x
  zobj_set $id w $w
  zobj_set $id h $h
  return 0
}

# BaseWidget_render <id> <win> — border + title.
BaseWidget_render() {
  emulate -L zsh
  setopt localoptions
  local id=$1 win=$2
  integer x y w h
  x=$(zobj_get $id x)
  y=$(zobj_get $id y)
  w=$(zobj_get $id w)
  h=$(zobj_get $id h)
  local title=$(zobj_get $id title)
  ztui_widget_role $win window
  ztui_widget_box $win $y $x $h $w
  if [[ -n $title ]]; then
    ztui_widget_role $win title
    ztui_widget_text $win $y $(( x + 2 )) " $title "
    ztui_widget_role $win window
  fi
  return 0
}

# BaseWidget_handle_key <id> <key> — ESC cancels, everything else is ignored.
BaseWidget_handle_key() {
  emulate -L zsh
  setopt localoptions
  local id=$1 key=$2
  case $key in
    esc) ZOBJ_RESULT=cancel ;;
    *)   ZOBJ_RESULT=none ;;
  esac
  return 0
}

BaseWidget_destructor() {
  emulate -L zsh
  setopt localoptions
  return 0
}
