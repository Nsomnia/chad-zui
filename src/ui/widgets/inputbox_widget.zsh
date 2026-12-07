# src/ui/widgets/inputbox_widget.zsh — InputBoxWidget: text-buffer-backed input.
emulate -L zsh
setopt localoptions

# InputBoxWidget_constructor <id> [key=value ...]
# Props: label (prompt above the field), value (initial text), placeholder
# (shown dimmed when empty), char_limit (0 = unlimited), password (0/1:
# mask with *), validate (regex the value must match on Enter), error,
# text, cursor (0-based, chars before the cursor), scroll, buf (text-buffer
# id when ztui_textbuf_* is available, else empty and the widget edits its
# own props with the fallback helpers below). Extends BaseWidget.
# Result: select:<text> on Enter when valid, cancel on ESC.
InputBoxWidget_constructor() {
  emulate -L zsh
  setopt localoptions
  local id=$1
  shift
  BaseWidget_constructor $id "$@"
  local value=$(zobj_get $id value)
  zobj_set $id text "$value"
  zobj_set $id cursor ${#value}
  zobj_set $id scroll 0
  local limit=$(zobj_get $id char_limit)
  [[ -z $limit ]] && zobj_set $id char_limit 0
  local password=$(zobj_get $id password)
  [[ -z $password ]] && zobj_set $id password 0
  zobj_set $id error ""
  zobj_set $id buf ""
  if (( ${+functions[ztui_textbuf_new]} )); then
    ztui_textbuf_new "${id}_tb" "$value"
    zobj_set $id buf "${id}_tb"
  fi
  ZOBJ_RESULT=none
  return 0
}

# _ztui_inputbox_sync <id> — copy text/cursor/scroll back from the text
# buffer into the widget props (no-op when no buffer is in use).
_ztui_inputbox_sync() {
  emulate -L zsh
  setopt localoptions
  local id=$1
  local buf=$(zobj_get $id buf)
  [[ -z $buf ]] && return 0
  (( ${+functions[ztui_textbuf_value]} )) || return 0
  local text=$(ztui_textbuf_value $buf)
  zobj_set $id text "$text"
  local ref="__ZTUI_TEXTBUF_${buf}[cursor]"
  local sref="__ZTUI_TEXTBUF_${buf}[scroll]"
  integer c=0 s=0
  c=${(P)ref}
  s=${(P)sref}
  zobj_set $id cursor $c
  zobj_set $id scroll $s
  return 0
}

# _ztui_inputbox_fix_scroll <id> <width> — keep the cursor inside the
# visible field window.
_ztui_inputbox_fix_scroll() {
  emulate -L zsh
  setopt localoptions
  local id=$1 width=$2
  integer cursor scroll
  cursor=$(zobj_get $id cursor)
  scroll=$(zobj_get $id scroll)
  (( width < 1 )) && width=1
  (( cursor < scroll )) && scroll=$cursor
  (( cursor >= scroll + width )) && scroll=$(( cursor - width + 1 ))
  (( scroll < 0 )) && scroll=0
  zobj_set $id scroll $scroll
  return 0
}

# Fallback editing helpers (used only when ztui_textbuf_* is unavailable).
_ztui_inputbox_insert() {
  emulate -L zsh
  setopt localoptions
  local id=$1 char=$2
  local text=$(zobj_get $id text)
  integer cursor limit
  cursor=$(zobj_get $id cursor)
  limit=$(zobj_get $id char_limit)
  if [[ $limit == <-> ]] && (( limit > 0 && ${#text} >= limit )); then return 0; fi
  text=${text[1,cursor]}$char${text[cursor+1,-1]}
  zobj_set $id text "$text"
  zobj_set $id cursor $(( cursor + 1 ))
  return 0
}

_ztui_inputbox_backspace() {
  emulate -L zsh
  setopt localoptions
  local id=$1
  local text=$(zobj_get $id text)
  integer cursor
  cursor=$(zobj_get $id cursor)
  (( cursor > 0 )) || return 0
  text=${text[1,cursor-1]}${text[cursor+1,-1]}
  zobj_set $id text "$text"
  zobj_set $id cursor $(( cursor - 1 ))
  return 0
}

_ztui_inputbox_delete() {
  emulate -L zsh
  setopt localoptions
  local id=$1
  local text=$(zobj_get $id text)
  integer cursor
  cursor=$(zobj_get $id cursor)
  (( cursor < ${#text} )) || return 0
  text=${text[1,cursor]}${text[cursor+2,-1]}
  zobj_set $id text "$text"
  return 0
}

_ztui_inputbox_word_delete() {
  emulate -L zsh
  setopt localoptions
  local id=$1
  local text=$(zobj_get $id text)
  integer cursor
  cursor=$(zobj_get $id cursor)
  local prefix=${text[1,cursor]} rest=${text[cursor+1,-1]}
  while [[ -n $prefix && $prefix[-1] == ' ' ]]; do prefix=${prefix[1,-2]}; done
  while [[ -n $prefix && $prefix[-1] != ' ' ]]; do prefix=${prefix[1,-2]}; done
  zobj_set $id text "$prefix$rest"
  zobj_set $id cursor ${#prefix}
  return 0
}

_ztui_inputbox_clear_line() {
  emulate -L zsh
  setopt localoptions
  zobj_set $1 text ""
  zobj_set $1 cursor 0
  zobj_set $1 scroll 0
  return 0
}

_ztui_inputbox_move() {
  emulate -L zsh
  setopt localoptions
  local id=$1 dir=$2
  local text=$(zobj_get $id text)
  integer cursor
  cursor=$(zobj_get $id cursor)
  case $dir in
    left)  (( cursor > 0 )) && (( cursor-- )) ;;
    right) (( cursor < ${#text} )) && (( cursor++ )) ;;
    home)  cursor=0 ;;
    end)   cursor=${#text} ;;
  esac
  zobj_set $id cursor $cursor
  return 0
}

# _ztui_inputbox_valid <id> — 0 when the value matches --validate (or no
# validation was configured). Uses PCRE via zsh/pcre when available.
_ztui_inputbox_valid() {
  emulate -L zsh
  setopt localoptions
  local id=$1
  local pattern=$(zobj_get $id validate) text=$(zobj_get $id text)
  [[ -z $pattern ]] && return 0
  zmodload zsh/pcre 2>/dev/null
  [[ $text =~ $pattern ]]
}

# ZTUI_INPUT_VISIBLE / ZTUI_INPUT_CURSORCOL — visible field text and the
# cursor column inside it, for the given field width.
typeset -g ZTUI_INPUT_VISIBLE=""
typeset -gi ZTUI_INPUT_CURSORCOL=0

_ztui_inputbox_visible() {
  emulate -L zsh
  setopt localoptions
  local id=$1 width=$2
  local text=$(zobj_get $id text)
  integer cursor scroll
  cursor=$(zobj_get $id cursor)
  scroll=$(zobj_get $id scroll)
  (( width < 1 )) && width=1
  ZTUI_INPUT_VISIBLE=${text[scroll+1,scroll+width]}
  ZTUI_INPUT_CURSORCOL=$(( cursor - scroll ))
  return 0
}

InputBoxWidget_measure() {
  emulate -L zsh
  setopt localoptions
  local id=$1
  integer longest=0 w h
  local s
  for s in "$(zobj_get $id label)" "$(zobj_get $id placeholder)" "$(zobj_get $id text)"; do
    (( ${#s} > longest )) && longest=${#s}
  done
  integer cols
  cols=$(ztui_widget_cols)
  w=$(( longest + 6 ))
  (( w < 24 )) && w=24
  (( w > cols - 4 )) && w=$(( cols - 4 ))
  h=4
  [[ -n $(zobj_get $id label) ]] && h=5
  zobj_set $id w $w
  zobj_set $id h $h
  return 0
}

InputBoxWidget_layout() {
  emulate -L zsh
  setopt localoptions
  BaseWidget_layout $1
  return 0
}

InputBoxWidget_render() {
  emulate -L zsh
  setopt localoptions
  local id=$1 win=$2
  BaseWidget_render $id $win
  integer x y w h field_y field_w
  x=$(zobj_get $id x); y=$(zobj_get $id y)
  w=$(zobj_get $id w); h=$(zobj_get $id h)
  field_w=$(( w - 4 ))
  local label=$(zobj_get $id label)
  if [[ -n $label ]]; then
    ztui_widget_role $win text
    ztui_widget_text $win $(( y + 1 )) $(( x + 2 )) "$label"
    field_y=$(( y + 2 ))
  else
    field_y=$(( y + 1 ))
  fi
  _ztui_inputbox_fix_scroll $id $field_w
  _ztui_inputbox_visible $id $field_w
  local shown=$ZTUI_INPUT_VISIBLE
  if [[ -z $(zobj_get $id text) && -n $(zobj_get $id placeholder) ]]; then
    ztui_widget_role $win dim
    shown=$(zobj_get $id placeholder)
    shown=${shown[1,field_w]}
  elif [[ $(zobj_get $id password) == 1 ]]; then
    ztui_widget_role $win text
    shown=${shown//?/*}
  else
    ztui_widget_role $win text
  fi
  ztui_widget_text $win $field_y $(( x + 2 )) "$shown"
  ztui_widget_role $win window
  if [[ -n $(zobj_get $id error) ]]; then
    ztui_widget_role $win title
    ztui_widget_text $win $(( y + h - 2 )) $(( x + 2 )) "$(zobj_get $id error)"
    ztui_widget_role $win window
  fi
  (( ${+builtins[zcurses]} )) && zcurses move $win $field_y $(( x + 2 + ZTUI_INPUT_CURSORCOL )) 2>/dev/null
  return 0
}

# InputBoxWidget_handle_key <id> <key>
# Editing keys update the text buffer (or the fallback state); Enter
# validates and returns select:<text>; ESC cancels.
InputBoxWidget_handle_key() {
  emulate -L zsh
  setopt localoptions
  local id=$1 key=$2
  integer w field_w
  w=$(zobj_get $id w)
  (( w == 0 )) && { InputBoxWidget_measure $id; w=$(zobj_get $id w); }
  field_w=$(( w - 4 ))
  local buf=$(zobj_get $id buf)
  local use_buf=0
  [[ -n $buf ]] && (( ${+functions[ztui_textbuf_insert]} )) && use_buf=1
  case $key in
    esc)
      ZOBJ_RESULT=cancel
      return 0
      ;;
    enter)
      if _ztui_inputbox_valid $id; then
        ZOBJ_RESULT="select:$(zobj_get $id text)"
      else
        zobj_set $id error "Invalid input"
        ZOBJ_RESULT=none
      fi
      return 0
      ;;
    backspace)
      if (( use_buf )); then ztui_textbuf_backspace $buf; _ztui_inputbox_sync $id
      else _ztui_inputbox_backspace $id; fi
      ;;
    delete)
      if (( use_buf )); then ztui_textbuf_delete $buf; _ztui_inputbox_sync $id
      else _ztui_inputbox_delete $id; fi
      ;;
    left)
      if (( use_buf )); then ztui_textbuf_move $buf left; _ztui_inputbox_sync $id
      else _ztui_inputbox_move $id left; fi
      ;;
    right)
      if (( use_buf )); then ztui_textbuf_move $buf right; _ztui_inputbox_sync $id
      else _ztui_inputbox_move $id right; fi
      ;;
    home|ctrl_a)
      if (( use_buf )); then ztui_textbuf_move $buf home; _ztui_inputbox_sync $id
      else _ztui_inputbox_move $id home; fi
      ;;
    end|ctrl_e)
      if (( use_buf )); then ztui_textbuf_move $buf end; _ztui_inputbox_sync $id
      else _ztui_inputbox_move $id end; fi
      ;;
    ctrl_w)
      if (( use_buf )); then ztui_textbuf_word_delete $buf; _ztui_inputbox_sync $id
      else _ztui_inputbox_word_delete $id; fi
      ;;
    ctrl_u)
      if (( use_buf )); then ztui_textbuf_clear_line $buf; _ztui_inputbox_sync $id
      else _ztui_inputbox_clear_line $id; fi
      ;;
    space)
      if (( use_buf )); then
        local cur=$(ztui_textbuf_value $buf) limit=$(zobj_get $id char_limit)
        if [[ $limit == <-> ]] && (( limit > 0 && ${#cur} >= limit )); then
          ZOBJ_RESULT=none; return 0
        fi
        ztui_textbuf_insert $buf " "; _ztui_inputbox_sync $id
      else
        _ztui_inputbox_insert $id " "
      fi
      ;;
    *)
      if [[ ${#key} == 1 ]]; then
        if (( use_buf )); then
          local cur=$(ztui_textbuf_value $buf) limit=$(zobj_get $id char_limit)
          if [[ $limit == <-> ]] && (( limit > 0 && ${#cur} >= limit )); then
            ZOBJ_RESULT=none; return 0
          fi
          ztui_textbuf_insert $buf "$key"; _ztui_inputbox_sync $id
        else
          _ztui_inputbox_insert $id "$key"
        fi
      else
        ZOBJ_RESULT=none
        return 0
      fi
      ;;
  esac
  zobj_set $id error ""
  _ztui_inputbox_fix_scroll $id $field_w
  ZOBJ_RESULT=none
  return 0
}

InputBoxWidget_destructor() {
  emulate -L zsh
  setopt localoptions
  return 0
}
