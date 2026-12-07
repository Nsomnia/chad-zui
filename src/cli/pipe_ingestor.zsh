# src/cli/pipe_ingestor.zsh — Stdin line/delimiter/column parser (e.g., lsblk, ps, find)
emulate -L zsh
setopt localoptions

# Items read from a piped stdin by ztui_pipe_read (one entry per line).
typeset -ga ZTUI_PIPE_ITEMS=()
# Input field delimiter for ztui_pipe_read_columns (default: whitespace).
typeset -g ZTUI_PIPE_DELIM=

# ztui_pipe_read — read stdin lines into global array ZTUI_PIPE_ITEMS when
# stdin is not a terminal; otherwise leave the array empty. Uses the
# builtin `read` only (no external binaries). Returns 0 either way; the
# array is empty when there was nothing piped. Call this BEFORE the TUI
# attaches /dev/tty to stdin, or the pipe will be unreachable.
ztui_pipe_read() {
  emulate -L zsh
  setopt localoptions
  ZTUI_PIPE_ITEMS=()
  if [[ -t 0 ]]; then
    return 0
  fi
  local line
  while IFS= read -r line; do
    ZTUI_PIPE_ITEMS+=("$line")
  done
  return 0
}

# ztui_pipe_read_columns [n] — like ztui_pipe_read, but splits each piped
# line on ZTUI_PIPE_DELIM (whitespace when unset) and keeps only column
# <n> (1-based; 0 keeps the whole line). Result in ZTUI_PIPE_ITEMS.
ztui_pipe_read_columns() {
  emulate -L zsh
  setopt localoptions
  local col=${1:-0}
  ztui_pipe_read
  (( col <= 0 )) && return 0
  local -a out line_parts
  local line
  # ${=...} splits on $IFS, so a custom delimiter is applied by setting
  # IFS locally (the (s[...]) flag cannot take a variable delimiter).
  local IFS=${ZTUI_PIPE_DELIM:-$' \t\n'}
  for line in $ZTUI_PIPE_ITEMS; do
    line_parts=(${=line})
    if (( col <= ${#line_parts} )); then
      out+=("${line_parts[$col]}")
    fi
  done
  ZTUI_PIPE_ITEMS=($out)
  return 0
}

# ztui_pipe_has_input — true when stdin is a pipe/file (not a tty).
ztui_pipe_has_input() {
  emulate -L zsh
  setopt localoptions
  [[ ! -t 0 ]]
}
