# tests/unit/test_text_buffer.zsh — Unit tests for src/ui/input/text_buffer.zsh.
emulate -L zsh
setopt localoptions

source "${${(%):-%x}:h:h}/test_helpers.zsh"

# _tb_val <id> — print the buffer value (thin wrapper so assertions stay readable).
_tb_val() {
  emulate -L zsh
  setopt localoptions
  ztui_textbuf_value "$1"
}

# _tb_cursor <id> — print the cursor position.
_tb_cursor() {
  emulate -L zsh
  setopt localoptions
  ztui_textbuf_cursor "$1"
}

# _tb_visible <id> <width> — run ztui_textbuf_visible directly (NOT in
# $() — it mutates the stored scroll offset) and print $ZTUI_TEXTBUF_VISIBLE.
_tb_visible() {
  emulate -L zsh
  setopt localoptions
  ztui_textbuf_visible "$1" "$2" >/dev/null
  print -r -- "$ZTUI_TEXTBUF_VISIBLE"
}

_t_tb_new_value_cursor() {
  emulate -L zsh
  setopt localoptions
  local st
  ztui_textbuf_new tb_a
  t_status 0 $? "textbuf_new with no initial text returns 0"
  t_eq "" "$(_tb_val tb_a)" "a new buffer is empty"
  t_eq "0" "$(_tb_cursor tb_a)" "a new empty buffer has cursor 0"
  t_eq "0" "$(ztui_textbuf_length tb_a)" "a new empty buffer has length 0"
  t_eq "0" "$(ztui_textbuf_scroll tb_a)" "a new buffer has scroll offset 0"

  ztui_textbuf_new tb_b "hello"
  t_eq "hello" "$(_tb_val tb_b)" "textbuf_new with initial text stores it"
  t_eq "5" "$(_tb_cursor tb_b)" "cursor starts at the end of the initial text"
  t_eq "5" "$(ztui_textbuf_length tb_b)" "length counts the initial text"

  ztui_textbuf_new "bad-id" 2>/dev/null
  st=$?
  t_status 2 $st "textbuf_new rejects an id with a dash"
  ztui_textbuf_new "" 2>/dev/null
  st=$?
  t_status 2 $st "textbuf_new rejects an empty id"
  ztui_textbuf_value tb_nope 2>/dev/null
  st=$?
  t_status 1 $st "textbuf_value on a missing buffer returns 1"
  ztui_textbuf_destroy tb_a
  ztui_textbuf_destroy tb_b
}

_t_tb_insert() {
  emulate -L zsh
  setopt localoptions
  ztui_textbuf_new tb_i
  ztui_textbuf_insert tb_i "a"
  ztui_textbuf_insert tb_i "b"
  ztui_textbuf_insert tb_i "c"
  t_eq "abc" "$(_tb_val tb_i)" "insert appends at the cursor"
  t_eq "3" "$(_tb_cursor tb_i)" "cursor advances past each insert"
  ztui_textbuf_move tb_i left
  ztui_textbuf_move tb_i left
  ztui_textbuf_insert tb_i "X"
  t_eq "aXbc" "$(_tb_val tb_i)" "insert splits the text at the cursor"
  t_eq "2" "$(_tb_cursor tb_i)" "cursor sits after the inserted character"
  ztui_textbuf_insert tb_i "yz"
  t_eq "aXyzbc" "$(_tb_val tb_i)" "insert accepts a short string, not just one char"
  t_eq "4" "$(_tb_cursor tb_i)" "cursor advances by the inserted string length"
  ztui_textbuf_insert tb_nope "x" 2>/dev/null
  t_status 1 $? "insert on a missing buffer returns 1"
  ztui_textbuf_destroy tb_i
}

_t_tb_backspace_delete() {
  emulate -L zsh
  setopt localoptions
  ztui_textbuf_new tb_d "hello"
  ztui_textbuf_backspace tb_d
  t_eq "hell" "$(_tb_val tb_d)" "backspace deletes the char left of the cursor"
  t_eq "4" "$(_tb_cursor tb_d)" "backspace moves the cursor left"
  ztui_textbuf_move tb_d home
  ztui_textbuf_backspace tb_d
  t_eq "hell" "$(_tb_val tb_d)" "backspace at the start is a no-op"
  t_eq "0" "$(_tb_cursor tb_d)" "backspace at the start leaves the cursor at 0"
  ztui_textbuf_delete tb_d
  t_eq "ell" "$(_tb_val tb_d)" "delete removes the char under the cursor"
  t_eq "0" "$(_tb_cursor tb_d)" "delete does not move the cursor"
  ztui_textbuf_move tb_d end
  ztui_textbuf_delete tb_d
  t_eq "ell" "$(_tb_val tb_d)" "delete at the end is a no-op"
  ztui_textbuf_move tb_d left
  ztui_textbuf_delete tb_d
  t_eq "el" "$(_tb_val tb_d)" "delete removes the char before the end"
  ztui_textbuf_destroy tb_d
}

_t_tb_word_delete_clear() {
  emulate -L zsh
  setopt localoptions
  ztui_textbuf_new tb_w "hello world"
  ztui_textbuf_word_delete tb_w
  t_eq "hello " "$(_tb_val tb_w)" "word_delete removes the word left of the cursor"
  t_eq "6" "$(_tb_cursor tb_w)" "word_delete leaves the cursor after the kept space"
  ztui_textbuf_word_delete tb_w
  t_eq "" "$(_tb_val tb_w)" "a second word_delete eats the spaces and the previous word"
  t_eq "0" "$(_tb_cursor tb_w)" "cursor is home after deleting everything"
  ztui_textbuf_word_delete tb_w
  t_eq "" "$(_tb_val tb_w)" "word_delete on an empty buffer is a no-op"

  ztui_textbuf_new tb_c "some text here"
  ztui_textbuf_clear_line tb_c
  t_eq "" "$(_tb_val tb_c)" "clear_line empties the buffer"
  t_eq "0" "$(_tb_cursor tb_c)" "clear_line homes the cursor"
  t_eq "0" "$(ztui_textbuf_scroll tb_c)" "clear_line resets the scroll offset"
  ztui_textbuf_destroy tb_w
  ztui_textbuf_destroy tb_c
}

_t_tb_move() {
  emulate -L zsh
  setopt localoptions
  local st
  ztui_textbuf_new tb_m "abcd"
  ztui_textbuf_move tb_m left
  t_eq "3" "$(_tb_cursor tb_m)" "move left decrements the cursor"
  ztui_textbuf_move tb_m right
  t_eq "4" "$(_tb_cursor tb_m)" "move right increments the cursor"
  ztui_textbuf_move tb_m right
  t_eq "4" "$(_tb_cursor tb_m)" "move right clamps at the end"
  ztui_textbuf_move tb_m home
  t_eq "0" "$(_tb_cursor tb_m)" "move home goes to 0"
  ztui_textbuf_move tb_m left
  t_eq "0" "$(_tb_cursor tb_m)" "move left clamps at 0"
  ztui_textbuf_move tb_m end
  t_eq "4" "$(_tb_cursor tb_m)" "move end goes to the text length"
  ztui_textbuf_move tb_m sideways 2>/dev/null
  st=$?
  t_status 2 $st "move with an unknown direction returns 2"
  t_eq "4" "$(_tb_cursor tb_m)" "a bad move leaves the cursor unchanged"
  ztui_textbuf_destroy tb_m
}

_t_tb_visible() {
  emulate -L zsh
  setopt localoptions
  ztui_textbuf_new tb_v "abcdefghij"
  # Cursor is at the end (10); a 5-wide field must scroll to show it.
  # NOTE: ztui_textbuf_visible must be called directly, not inside
  # $(...): a command substitution runs in a subshell, so the scroll
  # offset it stores would be lost in the parent.
  ztui_textbuf_visible tb_v 5 >/dev/null
  t_eq "fghij 5" "$ZTUI_TEXTBUF_VISIBLE" "visible scrolls right so the end cursor is shown"
  t_eq "5" "$(ztui_textbuf_scroll tb_v)" "visible stores the scroll offset it computed"
  ztui_textbuf_move tb_v home
  ztui_textbuf_visible tb_v 5 >/dev/null
  t_eq "abcde 0" "$ZTUI_TEXTBUF_VISIBLE" "visible scrolls back home when the cursor goes home"
  t_eq "0" "$(ztui_textbuf_scroll tb_v)" "scroll offset returns to 0 at home"
  ztui_textbuf_move tb_v right
  ztui_textbuf_move tb_v right
  ztui_textbuf_move tb_v right
  ztui_textbuf_visible tb_v 5 >/dev/null
  t_eq "abcde 3" "$ZTUI_TEXTBUF_VISIBLE" "visible keeps the cursor in view without scrolling yet"
  ztui_textbuf_new tb_s "abc"
  ztui_textbuf_visible tb_s 10 >/dev/null
  t_eq "abc 3" "$ZTUI_TEXTBUF_VISIBLE" "a field wider than the text shows it whole"
  ztui_textbuf_visible tb_s 0 >/dev/null
  t_eq "c 1" "$ZTUI_TEXTBUF_VISIBLE" "a width below 1 is treated as 1 (shows the last char, cursor one past it)"
  ztui_textbuf_destroy tb_v
  ztui_textbuf_destroy tb_s
}

_t_tb_utf8() {
  emulate -L zsh
  setopt localoptions
  # The VM locale is POSIX (byte-oriented), so zsh counts bytes, not
  # characters, unless the shell is running under a UTF-8 locale. Only
  # run the multibyte assertions when this shell actually counts a
  # multibyte character as one character.
  local probe=é
  if (( ${#probe} != 1 )); then
    _ztui_test_skip_note "UTF-8 buffer tests need a UTF-8 locale (this shell counts 'é' as ${#probe} chars)"
    return 0
  fi
  ztui_textbuf_new tb_u "héllo"
  t_eq "5" "$(ztui_textbuf_length tb_u)" "length counts UTF-8 characters, not bytes"
  t_eq "5" "$(_tb_cursor tb_u)" "cursor counts UTF-8 characters"
  ztui_textbuf_insert tb_u "ü"
  t_eq "hélloü" "$(_tb_val tb_u)" "inserting a UTF-8 character works"
  t_eq "6" "$(ztui_textbuf_length tb_u)" "length grows by one character, not by bytes"
  ztui_textbuf_backspace tb_u
  t_eq "héllo" "$(_tb_val tb_u)" "backspace removes one whole UTF-8 character"
  ztui_textbuf_destroy tb_u
}

_t_tb_destroy() {
  emulate -L zsh
  setopt localoptions
  local st
  ztui_textbuf_new tb_x "data"
  ztui_textbuf_destroy tb_x
  st=$?
  t_status 0 $st "textbuf_destroy returns 0"
  ztui_textbuf_value tb_x 2>/dev/null
  st=$?
  t_status 1 $st "a destroyed buffer no longer answers"
  ztui_textbuf_destroy tb_x 2>/dev/null
  st=$?
  t_status 1 $st "destroying a missing buffer returns 1"
}

_t_tb_new_value_cursor
_t_tb_insert
_t_tb_backspace_delete
_t_tb_word_delete_clear
_t_tb_move
_t_tb_visible
_t_tb_utf8
_t_tb_destroy
