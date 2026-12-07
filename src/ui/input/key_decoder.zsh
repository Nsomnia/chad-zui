# src/ui/input/key_decoder.zsh — Normalise zcurses keystrokes to symbolic names.
emulate -L zsh
setopt localoptions

# ztui_key_decode <char> <kkey> — print the symbolic name for one keystroke.
#
# zcurses input fills <char> for printable keys and <kkey> for special keys
# (the KEY_ name minus its prefix, e.g. UP, PPAGE, BACKSPACE). Either
# argument may be empty. Control characters arrive in <char>:
# ^A -> ctrl_a, ^E -> ctrl_e, ^W -> ctrl_w, ^U -> ctrl_u.
# Printable characters pass through unchanged (so '/' stays '/' for
# list search). Prints nothing and returns 1 when both arguments are empty.
ztui_key_decode() {
  emulate -L zsh
  setopt localoptions
  local char=${1:-} kkey=${2:-}
  if [[ -z $char && -z $kkey ]]; then
    return 1
  fi
  # Tolerate a full KEY_ name as well as the bare name.
  kkey=${kkey#KEY_}
  case $kkey in
    UP)        print -r -- up; return 0 ;;
    DOWN)      print -r -- down; return 0 ;;
    LEFT)      print -r -- left; return 0 ;;
    RIGHT)     print -r -- right; return 0 ;;
    HOME)      print -r -- home; return 0 ;;
    END)       print -r -- end; return 0 ;;
    PPAGE)     print -r -- pgup; return 0 ;;
    NPAGE)     print -r -- pgdn; return 0 ;;
    BACKSPACE) print -r -- backspace; return 0 ;;
    ENTER)     print -r -- enter; return 0 ;;
    DC)        print -r -- delete; return 0 ;;
    IC)        print -r -- insert; return 0 ;;
  esac
  case $char in
    $'\001') print -r -- ctrl_a; return 0 ;;
    $'\005') print -r -- ctrl_e; return 0 ;;
    $'\027') print -r -- ctrl_w; return 0 ;;
    $'\025') print -r -- ctrl_u; return 0 ;;
    $'\003') print -r -- ctrl_c; return 0 ;;
    $'\n'|$'\r') print -r -- enter; return 0 ;;
    $'\t') print -r -- tab; return 0 ;;
    $'\033') print -r -- esc; return 0 ;;
    ' ') print -r -- space; return 0 ;;
    $'\177'|$'\010') print -r -- backspace; return 0 ;;
  esac
  print -r -- "$char"
  return 0
}
