# src/ui/input/text_buffer.zsh — Pure-logic scrolling text buffer (no curses).
emulate -L zsh
setopt localoptions

# State lives in one global assoc per buffer, named __ZTUI_TEXTBUF_<id>,
# with keys:
#   text   — full buffer contents
#   cursor — characters to the left of the cursor (0 .. ${#text})
#   scroll — horizontal viewport offset in characters
# Character counts and slices are character-based, so the buffer is
# UTF-8 aware whenever the locale is UTF-8 (zsh MULTIBYTE). With a
# byte-oriented locale (e.g. POSIX) the same code counts bytes instead.
# No function here touches curses or prints anything except the
# documented query functions.

# Registry of live buffer ids (avoids depending on zsh/parameter).
typeset -gA ZTUI_TEXTBUF_IDS
# Last result of ztui_textbuf_visible ("visible_text cursor_col").
# ztui_textbuf_visible mutates the stored scroll offset, so callers that
# need that mutation must call it directly (not inside $(...), which runs
# in a subshell) and read this global, or redirect its stdout to a file.
typeset -g ZTUI_TEXTBUF_VISIBLE=""

# --- internal helpers (dynamic assoc access) -------------------------------

# _ztui_textbuf_valid_id <id> — status 0 when <id> is safe to use in a
# variable name ([A-Za-z0-9_]+), else 1.
_ztui_textbuf_valid_id() {
  emulate -L zsh
  setopt localoptions
  # Non-empty and containing only characters safe in a variable name.
  # (Written without EXTENDED_GLOB so it works under plain `emulate -L zsh`.)
  [[ -n ${1:-} && ${1} != *[^A-Za-z0-9_]* ]]
}

# _ztui_textbuf_get <id> <key> — print the stored value.
_ztui_textbuf_get() {
  emulate -L zsh
  setopt localoptions
  local var="__ZTUI_TEXTBUF_${1}[${2}]"
  print -r -- "${(P)var}"
}

# _ztui_textbuf_set <id> <key> <value> — store a value.
_ztui_textbuf_set() {
  emulate -L zsh
  setopt localoptions
  eval "__ZTUI_TEXTBUF_${1}[${2}]=${(q)3}"
}

# _ztui_textbuf_exists <id> — status 0 when the buffer exists.
_ztui_textbuf_exists() {
  emulate -L zsh
  setopt localoptions
  _ztui_textbuf_valid_id "$1" || return 1
  [[ -n ${ZTUI_TEXTBUF_IDS[$1]:-} ]]
}

# --- public API ------------------------------------------------------------

# ztui_textbuf_new <id> [initial] — create a buffer, cursor at the end
# of <initial>. Returns 2 for an invalid id.
ztui_textbuf_new() {
  emulate -L zsh
  setopt localoptions
  local id=${1:-} initial=${2:-}
  _ztui_textbuf_valid_id "$id" || { print -u2 -r -- "ztui_textbuf_new: invalid id '$id'"; return 2; }
  eval "typeset -gA __ZTUI_TEXTBUF_${id}"
  ZTUI_TEXTBUF_IDS[$id]=1
  _ztui_textbuf_set "$id" text "$initial"
  _ztui_textbuf_set "$id" cursor "${#initial}"
  _ztui_textbuf_set "$id" scroll 0
  return 0
}

# ztui_textbuf_destroy <id> — drop a buffer.
ztui_textbuf_destroy() {
  emulate -L zsh
  setopt localoptions
  _ztui_textbuf_exists "$1" || return 1
  eval "unset __ZTUI_TEXTBUF_${1}"
  unset "ZTUI_TEXTBUF_IDS[$1]"
  return 0
}

# ztui_textbuf_value <id> — print the full text.
ztui_textbuf_value() {
  emulate -L zsh
  setopt localoptions
  _ztui_textbuf_exists "$1" || return 1
  _ztui_textbuf_get "$1" text
}

# ztui_textbuf_cursor <id> — print the cursor position (chars left of it).
ztui_textbuf_cursor() {
  emulate -L zsh
  setopt localoptions
  _ztui_textbuf_exists "$1" || return 1
  _ztui_textbuf_get "$1" cursor
}

# ztui_textbuf_scroll <id> — print the horizontal scroll offset.
ztui_textbuf_scroll() {
  emulate -L zsh
  setopt localoptions
  _ztui_textbuf_exists "$1" || return 1
  _ztui_textbuf_get "$1" scroll
}

# ztui_textbuf_length <id> — print the number of characters in the buffer.
ztui_textbuf_length() {
  emulate -L zsh
  setopt localoptions
  _ztui_textbuf_exists "$1" || return 1
  local text
  text=$(_ztui_textbuf_get "$1" text)
  print -r -- "${#text}"
}

# ztui_textbuf_insert <id> <char> — insert <char> (or a short string) at
# the cursor and advance the cursor past it.
ztui_textbuf_insert() {
  emulate -L zsh
  setopt localoptions
  _ztui_textbuf_exists "$1" || return 1
  local text cursor left right
  text=$(_ztui_textbuf_get "$1" text)
  cursor=$(_ztui_textbuf_get "$1" cursor)
  (( cursor < 0 )) && cursor=0
  (( cursor > ${#text} )) && cursor=${#text}
  left=${text[1,cursor]}
  right=${text[cursor+1,-1]}
  _ztui_textbuf_set "$1" text "${left}${2}${right}"
  _ztui_textbuf_set "$1" cursor $(( cursor + ${#2} ))
  return 0
}

# ztui_textbuf_backspace <id> — delete the character left of the cursor.
ztui_textbuf_backspace() {
  emulate -L zsh
  setopt localoptions
  _ztui_textbuf_exists "$1" || return 1
  local text cursor left right
  text=$(_ztui_textbuf_get "$1" text)
  cursor=$(_ztui_textbuf_get "$1" cursor)
  (( cursor <= 0 )) && return 0
  (( cursor > ${#text} )) && cursor=${#text}
  left=${text[1,cursor-1]}
  right=${text[cursor+1,-1]}
  _ztui_textbuf_set "$1" text "${left}${right}"
  _ztui_textbuf_set "$1" cursor $(( cursor - 1 ))
  return 0
}

# ztui_textbuf_delete <id> — delete the character under the cursor.
ztui_textbuf_delete() {
  emulate -L zsh
  setopt localoptions
  _ztui_textbuf_exists "$1" || return 1
  local text cursor left right
  text=$(_ztui_textbuf_get "$1" text)
  cursor=$(_ztui_textbuf_get "$1" cursor)
  (( cursor < 0 )) && cursor=0
  (( cursor >= ${#text} )) && return 0
  left=${text[1,cursor]}
  right=${text[cursor+2,-1]}
  _ztui_textbuf_set "$1" text "${left}${right}"
  return 0
}

# ztui_textbuf_word_delete <id> — Ctrl-W: delete the word immediately
# left of the cursor (readline unix-word-rubout behaviour). Whitespace
# before the word is kept, so a second Ctrl-W deletes the spaces and
# then the previous word.
ztui_textbuf_word_delete() {
  emulate -L zsh
  setopt localoptions
  _ztui_textbuf_exists "$1" || return 1
  local text cursor pos left right
  text=$(_ztui_textbuf_get "$1" text)
  cursor=$(_ztui_textbuf_get "$1" cursor)
  (( cursor <= 0 )) && return 0
  (( cursor > ${#text} )) && cursor=${#text}
  pos=$cursor
  while (( pos > 0 )) && [[ ${text[pos]} == ' ' ]]; do
    (( pos-- ))
  done
  while (( pos > 0 )) && [[ ${text[pos]} != ' ' ]]; do
    (( pos-- ))
  done
  left=${text[1,pos]}
  right=${text[cursor+1,-1]}
  _ztui_textbuf_set "$1" text "${left}${right}"
  _ztui_textbuf_set "$1" cursor $pos
  return 0
}

# ztui_textbuf_clear_line <id> — Ctrl-U: empty the buffer, cursor home.
ztui_textbuf_clear_line() {
  emulate -L zsh
  setopt localoptions
  _ztui_textbuf_exists "$1" || return 1
  _ztui_textbuf_set "$1" text ""
  _ztui_textbuf_set "$1" cursor 0
  _ztui_textbuf_set "$1" scroll 0
  return 0
}

# ztui_textbuf_move <id> left|right|home|end — move the cursor, clamped.
# Returns 2 for an unknown direction.
ztui_textbuf_move() {
  emulate -L zsh
  setopt localoptions
  _ztui_textbuf_exists "$1" || return 1
  local text cursor
  text=$(_ztui_textbuf_get "$1" text)
  cursor=$(_ztui_textbuf_get "$1" cursor)
  case $2 in
    left)  (( cursor > 0 )) && (( cursor-- )) ;;
    right) (( cursor < ${#text} )) && (( cursor++ )) ;;
    home)  cursor=0 ;;
    end)   cursor=${#text} ;;
    *) print -u2 -r -- "ztui_textbuf_move: unknown direction '$2'"; return 2 ;;
  esac
  _ztui_textbuf_set "$1" cursor $cursor
  return 0
}

# ztui_textbuf_visible <id> <width> — print "visible_text cursor_col":
# the slice of the buffer shown in a <width>-wide field, and the cursor
# column within it. Adjusts the stored scroll offset so the cursor is
# always visible. Widths below 1 are treated as 1.
ztui_textbuf_visible() {
  emulate -L zsh
  setopt localoptions
  _ztui_textbuf_exists "$1" || return 1
  local width=${2:-1} text cursor scroll visible cursor_col
  (( width < 1 )) && width=1
  text=$(_ztui_textbuf_get "$1" text)
  cursor=$(_ztui_textbuf_get "$1" cursor)
  scroll=$(_ztui_textbuf_get "$1" scroll)
  (( cursor < 0 )) && cursor=0
  (( cursor > ${#text} )) && cursor=${#text}
  (( scroll < 0 )) && scroll=0
  # The cursor is visible when scroll <= cursor <= scroll + width, so it
  # may sit one past the last visible character (cursor_col == width) at
  # the end of the text; the window then shows the last <width> chars.
  if (( cursor < scroll )); then
    scroll=$cursor
  elif (( cursor > scroll + width )); then
    scroll=$(( cursor - width ))
  fi
  _ztui_textbuf_set "$1" scroll $scroll
  visible=${text[scroll+1,scroll+width]}
  cursor_col=$(( cursor - scroll ))
  ZTUI_TEXTBUF_VISIBLE="${visible} ${cursor_col}"
  print -r -- "$ZTUI_TEXTBUF_VISIBLE"
  return 0
}
