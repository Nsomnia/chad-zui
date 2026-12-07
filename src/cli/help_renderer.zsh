# src/cli/help_renderer.zsh — Richly colored, styled usage & help output generator per mode
emulate -L zsh
setopt localoptions

# ANSI styling (raw escapes; printed to stdout whether or not it is a
# tty, so `ztui --help | less` still shows the styling).
typeset -g ZTUI_HELP_BOLD=$'\e[1m'
typeset -g ZTUI_HELP_DIM=$'\e[2m'
typeset -g ZTUI_HELP_UNDERLINE=$'\e[4m'
typeset -g ZTUI_HELP_REVERSE=$'\e[7m'
typeset -g ZTUI_HELP_RESET=$'\e[0m'
typeset -g ZTUI_HELP_CYAN=$'\e[36m'
typeset -g ZTUI_HELP_YELLOW=$'\e[33m'
typeset -g ZTUI_HELP_GREEN=$'\e[32m'

# _ztui_help_title <text> — bold underlined section heading.
_ztui_help_title() {
  emulate -L zsh
  setopt localoptions
  print -r -- "${ZTUI_HELP_BOLD}${ZTUI_HELP_UNDERLINE}$1${ZTUI_HELP_RESET}"
}

# _ztui_help_flag <flag> <desc> — one flag row: flag in bold, desc plain.
_ztui_help_flag() {
  emulate -L zsh
  setopt localoptions
  print -r -- "  ${ZTUI_HELP_BOLD}$1${ZTUI_HELP_RESET}  $2"
}

# _ztui_help_exit_codes — the shared exit-code block.
_ztui_help_exit_codes() {
  emulate -L zsh
  setopt localoptions
  _ztui_help_title "EXIT CODES"
  print -r -- "  ${ZTUI_HELP_BOLD}0${ZTUI_HELP_RESET}    OK / Yes / selection confirmed"
  print -r -- "  ${ZTUI_HELP_BOLD}1${ZTUI_HELP_RESET}    Cancel / No"
  print -r -- "  ${ZTUI_HELP_BOLD}2${ZTUI_HELP_RESET}    Help / Extra (help was shown)"
  print -r -- "  ${ZTUI_HELP_BOLD}130${ZTUI_HELP_RESET}  ESC pressed or SIGINT received"
  print
}

# _ztui_help_keys <lines...> — the shared key block header plus lines.
_ztui_help_keys() {
  emulate -L zsh
  setopt localoptions
  _ztui_help_title "KEYS"
  local line
  for line in "$@"; do
    print -r -- "  $line"
  done
  print
}

_ztui_help_general() {
  emulate -L zsh
  setopt localoptions
  print -r -- "${ZTUI_HELP_BOLD}${ZTUI_HELP_CYAN}CHAD-ZUI${ZTUI_HELP_RESET} ${ZTUI_HELP_DIM}— the superior terminal user interface framework${ZTUI_HELP_RESET}"
  print -r -- "${ZTUI_HELP_DIM}Pure Zsh. No dialog, no whiptail, no gum. Just zsh/curses and spite.${ZTUI_HELP_RESET}"
  print
  _ztui_help_title "USAGE"
  print -r -- "  ${ZTUI_HELP_BOLD}ztui <mode> [options] [items...]${ZTUI_HELP_RESET}"
  print -r -- "  ${ZTUI_HELP_BOLD}ztui --help [mode]${ZTUI_HELP_RESET}      show this help, or help for one mode"
  print -r -- "  ${ZTUI_HELP_BOLD}ztui --version${ZTUI_HELP_RESET}          show the version"
  print
  print -r -- "  The TUI renders on ${ZTUI_HELP_BOLD}/dev/tty${ZTUI_HELP_RESET}; the result goes to"
  print -r -- "  ${ZTUI_HELP_BOLD}stdout${ZTUI_HELP_RESET} so it can be captured: ${ZTUI_HELP_DIM}CHOICE=\$(ztui choose a b c)${ZTUI_HELP_RESET}"
  print
  _ztui_help_title "MODES"
  print -r -- "  ${ZTUI_HELP_BOLD}infobox | msgbox${ZTUI_HELP_RESET}   information printout, optional scroll"
  print -r -- "  ${ZTUI_HELP_BOLD}confirm${ZTUI_HELP_RESET}            Yes / No dialog"
  print -r -- "  ${ZTUI_HELP_BOLD}multiselect${ZTUI_HELP_RESET}        checklist, [X] / [ ]"
  print -r -- "  ${ZTUI_HELP_BOLD}choose | radiolist${ZTUI_HELP_RESET} single-item selection, (o) / ( )"
  print -r -- "  ${ZTUI_HELP_BOLD}input | password${ZTUI_HELP_RESET}   single-line text input"
  print -r -- "  ${ZTUI_HELP_BOLD}numselect${ZTUI_HELP_RESET}          numerical spinbox"
  print -r -- "  ${ZTUI_HELP_BOLD}gauge | progress${ZTUI_HELP_RESET}   progress bar fed by stdin percentages"
  print -r -- "  ${ZTUI_HELP_BOLD}spin${ZTUI_HELP_RESET}               spinner around a long-running command"
  print -r -- "  ${ZTUI_HELP_BOLD}tree${ZTUI_HELP_RESET}               hierarchical tree selector / editor"
  print -r -- "  ${ZTUI_HELP_BOLD}form${ZTUI_HELP_RESET}               multi-field composite dialog"
  print -r -- "  ${ZTUI_HELP_BOLD}run <file.ztui>${ZTUI_HELP_RESET}     execute a declarative .ztui file"
  print -r -- "  ${ZTUI_HELP_BOLD}lint <file.ztui>${ZTUI_HELP_RESET}    validate a .ztui file or plugin"
  print
  _ztui_help_title "GLOBAL FLAGS"
  _ztui_help_flag "--title <text>" "window title (default: the mode name)"
  _ztui_help_flag "--timeout <secs>" "auto-dismiss / give up after N seconds (default: none)"
  _ztui_help_flag "--theme <preset>" "dialog_classic | tty_monochrome | modern_dark (default: dialog_classic)"
  _ztui_help_flag "--help" "show help and exit (status 2)"
  _ztui_help_flag "--version" "show the version and exit (status 0)"
  print
  _ztui_help_exit_codes
  _ztui_help_title "PIPELINE EXAMPLES"
  print -r -- "  ${ZTUI_HELP_DIM}lsblk -d -n -o NAME,SIZE,MODEL | ztui multiselect --title \"Select Target Disks\" --min 1 --max 2${ZTUI_HELP_RESET}"
  print -r -- "  ${ZTUI_HELP_DIM}printf 'alpha\\nbeta\\ngamma\\n' | ztui choose --title \"Pick one\"${ZTUI_HELP_RESET}"
  print -r -- "  ${ZTUI_HELP_DIM}NAME=\$(ztui input --title \"Your name\" --placeholder \"Danny Steel\")${ZTUI_HELP_RESET}"
  print
}

_ztui_help_msgbox() {
  _ztui_help_title "ztui msgbox — INFORMATION PRINTOUT"
  print -r -- "  ${ZTUI_HELP_BOLD}ztui msgbox [--scroll] [--timeout <secs>] [--ok-label <text>] <text...>${ZTUI_HELP_RESET}"
  print -r -- "  ${ZTUI_HELP_BOLD}ztui infobox <text...>${ZTUI_HELP_RESET}  (alias)"
  print
  print -r -- "  Shows a message in a bordered window. Text comes from the"
  print -r -- "  arguments, or from piped stdin when no arguments are given."
  print
  _ztui_help_title "FLAGS"
  _ztui_help_flag "--scroll" "scrollable viewport for long text (default: off)"
  _ztui_help_flag "--timeout <secs>" "auto-dismiss after N seconds (default: none)"
  _ztui_help_flag "--ok-label <text>" "button label (default: OK)"
  _ztui_help_flag "--title <text>" "window title (default: Info)"
  print
  _ztui_help_keys \
    "${ZTUI_HELP_BOLD}Enter / Space${ZTUI_HELP_RESET}  dismiss" \
    "${ZTUI_HELP_BOLD}Up / Down${ZTUI_HELP_RESET}      scroll (with --scroll)" \
    "${ZTUI_HELP_BOLD}Esc${ZTUI_HELP_RESET}             dismiss (status 130)"
  _ztui_help_exit_codes
  print -r -- "  ${ZTUI_HELP_DIM}ztui msgbox --scroll --title \"README\" \"\$(cat README.md)\"${ZTUI_HELP_RESET}"
  print
}

_ztui_help_confirm() {
  _ztui_help_title "ztui confirm — BOOLEAN SELECT"
  print -r -- "  ${ZTUI_HELP_BOLD}ztui confirm [--cancel-button] [--default-no] [--yes-label <t>] [--no-label <t>] <question...>${ZTUI_HELP_RESET}"
  print
  _ztui_help_title "FLAGS"
  _ztui_help_flag "--cancel-button" "add a Cancel button (Esc / Cancel exits 1)"
  _ztui_help_flag "--default-no" "start with No focused (default: Yes focused)"
  _ztui_help_flag "--yes-label <text>" "Yes button label (default: Yes)"
  _ztui_help_flag "--no-label <text>" "No button label (default: No)"
  _ztui_help_flag "--title <text>" "window title (default: Confirm)"
  print
  _ztui_help_keys \
    "${ZTUI_HELP_BOLD}Left / Right / Tab${ZTUI_HELP_RESET}  move focus" \
    "${ZTUI_HELP_BOLD}Enter / Space${ZTUI_HELP_RESET}        choose the focused button" \
    "${ZTUI_HELP_BOLD}y / n${ZTUI_HELP_RESET}                 answer directly" \
    "${ZTUI_HELP_BOLD}Esc${ZTUI_HELP_RESET}                   cancel (status 130)"
  _ztui_help_exit_codes
  print -r -- "  ${ZTUI_HELP_DIM}if ztui confirm --title \"Wipe disk?\" \"Really format /dev/sda?\"; then echo yes; fi${ZTUI_HELP_RESET}"
  print
}

_ztui_help_multiselect() {
  _ztui_help_title "ztui multiselect — CHECKLIST SELECTION"
  print -r -- "  ${ZTUI_HELP_BOLD}ztui multiselect [--min <N>] [--max <N>] [--output-separator <sep>] [items...]${ZTUI_HELP_RESET}"
  print
  print -r -- "  Items come from the arguments, or from piped stdin when no"
  print -r -- "  arguments are given. Selected items are printed to stdout,"
  print -r -- "  joined by the output separator."
  print
  _ztui_help_title "FLAGS"
  _ztui_help_flag "--min <N>" "minimum selections required (default: 0)"
  _ztui_help_flag "--max <N>" "maximum selections allowed (default: no limit)"
  _ztui_help_flag "--output-separator <sep>" "joiner for the stdout result (default: newline)"
  _ztui_help_flag "--title <text>" "window title (default: Select)"
  print
  _ztui_help_keys \
    "${ZTUI_HELP_BOLD}Up / Down${ZTUI_HELP_RESET}   move" \
    "${ZTUI_HELP_BOLD}Space${ZTUI_HELP_RESET}       toggle [X] / [ ]" \
    "${ZTUI_HELP_BOLD}/${ZTUI_HELP_RESET}            live search / filter" \
    "${ZTUI_HELP_BOLD}Enter${ZTUI_HELP_RESET}       confirm (fails when --min is not met)" \
    "${ZTUI_HELP_BOLD}Esc${ZTUI_HELP_RESET}         cancel (status 130)"
  _ztui_help_exit_codes
  print -r -- "  ${ZTUI_HELP_DIM}lsblk -d -n -o NAME,SIZE,MODEL | ztui multiselect --title \"Select Target Disks\" --min 1 --max 2${ZTUI_HELP_RESET}"
  print
}

_ztui_help_choose() {
  _ztui_help_title "ztui choose — SINGLE-ITEM SELECTION"
  print -r -- "  ${ZTUI_HELP_BOLD}ztui choose [items...]${ZTUI_HELP_RESET}"
  print -r -- "  ${ZTUI_HELP_BOLD}ztui radiolist [items...]${ZTUI_HELP_RESET}  (alias)"
  print
  print -r -- "  Items come from the arguments, or from piped stdin when no"
  print -r -- "  arguments are given. The chosen item is printed to stdout."
  print
  _ztui_help_title "FLAGS"
  _ztui_help_flag "--title <text>" "window title (default: Choose)"
  print
  _ztui_help_keys \
    "${ZTUI_HELP_BOLD}Up / Down${ZTUI_HELP_RESET}   move" \
    "${ZTUI_HELP_BOLD}Enter${ZTUI_HELP_RESET}       select and exit" \
    "${ZTUI_HELP_BOLD}/${ZTUI_HELP_RESET}            live search / filter" \
    "${ZTUI_HELP_BOLD}Esc${ZTUI_HELP_RESET}         cancel (status 130)"
  _ztui_help_exit_codes
  print -r -- "  ${ZTUI_HELP_DIM}printf 'alpha\\nbeta\\ngamma\\n' | ztui choose --title \"Pick one\"${ZTUI_HELP_RESET}"
  print
}

_ztui_help_input() {
  _ztui_help_title "ztui input — DYNAMIC SINGLE-LINE TEXT INPUT"
  print -r -- "  ${ZTUI_HELP_BOLD}ztui input [--placeholder <t>] [--value <t>] [--char-limit <N>] [--validate <regex>]${ZTUI_HELP_RESET}"
  print -r -- "  ${ZTUI_HELP_BOLD}ztui password [--placeholder <t>] [--char-limit <N>]${ZTUI_HELP_RESET}  (masked with *)"
  print
  _ztui_help_title "FLAGS"
  _ztui_help_flag "--placeholder <text>" "greyed-out hint shown when empty"
  _ztui_help_flag "--value <text>" "initial value"
  _ztui_help_flag "--char-limit <N>" "maximum input length (default: none)"
  _ztui_help_flag "--password" "mask input with * (ztui password implies this)"
  _ztui_help_flag "--validate <regex>" "PCRE the input must match before Enter is accepted"
  _ztui_help_flag "--title <text>" "window title (default: Input)"
  print
  _ztui_help_keys \
    "${ZTUI_HELP_BOLD}Left / Right / Home / End${ZTUI_HELP_RESET}  move the cursor" \
    "${ZTUI_HELP_BOLD}Backspace / Delete${ZTUI_HELP_RESET}          edit" \
    "${ZTUI_HELP_BOLD}Ctrl-W${ZTUI_HELP_RESET}                      delete word" \
    "${ZTUI_HELP_BOLD}Ctrl-U${ZTUI_HELP_RESET}                      clear the line" \
    "${ZTUI_HELP_BOLD}Ctrl-A / Ctrl-E${ZTUI_HELP_RESET}             start / end of line" \
    "${ZTUI_HELP_BOLD}Enter${ZTUI_HELP_RESET}                       confirm (prints the text to stdout)" \
    "${ZTUI_HELP_BOLD}Esc${ZTUI_HELP_RESET}                         cancel (status 130)"
  _ztui_help_exit_codes
  print -r -- "  ${ZTUI_HELP_DIM}NAME=\$(ztui input --title \"Your name\" --placeholder \"Danny Steel\")${ZTUI_HELP_RESET}"
  print
}

_ztui_help_numselect() {
  _ztui_help_title "ztui numselect — NUMERICAL SELECTOR"
  print -r -- "  ${ZTUI_HELP_BOLD}ztui numselect [--min <N>] [--max <N>] [--step <N>] [--value <N>]${ZTUI_HELP_RESET}"
  print
  _ztui_help_title "FLAGS"
  _ztui_help_flag "--min <N>" "lowest value (default: 0)"
  _ztui_help_flag "--max <N>" "highest value (default: 100)"
  _ztui_help_flag "--step <N>" "single-step size (default: 1)"
  _ztui_help_flag "--value <N>" "starting value (default: --min)"
  _ztui_help_flag "--title <text>" "window title (default: Number)"
  print
  _ztui_help_keys \
    "${ZTUI_HELP_BOLD}Up / Down / + / -${ZTUI_HELP_RESET}   step once" \
    "${ZTUI_HELP_BOLD}PgUp / PgDn${ZTUI_HELP_RESET}         large step (10x step)" \
    "${ZTUI_HELP_BOLD}0-9${ZTUI_HELP_RESET}                  type a value directly" \
    "${ZTUI_HELP_BOLD}Enter${ZTUI_HELP_RESET}               confirm (prints the number)" \
    "${ZTUI_HELP_BOLD}Esc${ZTUI_HELP_RESET}                 cancel (status 130)"
  _ztui_help_exit_codes
  print -r -- "  ${ZTUI_HELP_DIM}JOBS=\$(ztui numselect --title \"Parallel jobs\" --min 1 --max 64 --step 1 --value 8)${ZTUI_HELP_RESET}"
  print
}

_ztui_help_gauge() {
  _ztui_help_title "ztui gauge — PROGRESS BAR FROM STDIN"
  print -r -- "  ${ZTUI_HELP_BOLD}<producer> | ztui gauge [--title <text>]${ZTUI_HELP_RESET}"
  print -r -- "  ${ZTUI_HELP_BOLD}ztui progress${ZTUI_HELP_RESET}  (alias)"
  print
  print -r -- "  Reads integer percentages (0-100) and dialog-compatible"
  print -r -- "  status messages (XXX blocks) from stdin and animates a bar."
  print
  _ztui_help_title "STDIN PROTOCOL"
  print -r -- "  ${ZTUI_HELP_DIM}A line with a bare number sets the percentage.${ZTUI_HELP_RESET}"
  print -r -- "  ${ZTUI_HELP_DIM}XXX / <message> / XXX blocks set the status line.${ZTUI_HELP_RESET}"
  print -r -- "  ${ZTUI_HELP_DIM}EOF ends the gauge (status 0).${ZTUI_HELP_RESET}"
  print
  _ztui_help_keys \
    "${ZTUI_HELP_BOLD}Esc${ZTUI_HELP_RESET}  abort (status 130)"
  _ztui_help_exit_codes
  print -r -- "  ${ZTUI_HELP_DIM}(for i in 0 25 50 75 100; do echo \$i; sleep 1; done) | ztui gauge --title \"Installing\"${ZTUI_HELP_RESET}"
  print
}

_ztui_help_spin() {
  _ztui_help_title "ztui spin — SPINNER AROUND A COMMAND"
  print -r -- "  ${ZTUI_HELP_BOLD}ztui spin [--title <text>] -- <command...>${ZTUI_HELP_RESET}"
  print
  print -r -- "  Runs the command in the background while a spinner animates."
  print -r -- "  Exits with the command's exit status when it finishes."
  print -r -- "  ${ZTUI_HELP_DIM}Note: ESC is not polled while the spinner drives the animation.${ZTUI_HELP_RESET}"
  print
  _ztui_help_title "FLAGS"
  _ztui_help_flag "--title <text>" "window title (default: Working...)"
  print
  _ztui_help_keys \
    "${ZTUI_HELP_BOLD}Esc${ZTUI_HELP_RESET}  abort (status 130; the command keeps running in the background)"
  _ztui_help_exit_codes
  print -r -- "  ${ZTUI_HELP_DIM}ztui spin --title \"Building\" -- make -j8${ZTUI_HELP_RESET}"
  print
}

_ztui_help_tree() {
  _ztui_help_title "ztui tree — HIERARCHICAL TREE SELECTOR / EDITOR"
  print -r -- "  ${ZTUI_HELP_BOLD}ztui tree [--title <text>] [nodes...]${ZTUI_HELP_RESET}"
  print
  print -r -- "  Nodes come from the arguments (one per line, / separates"
  print -r -- "  levels) or from piped stdin. The selected node's path is"
  print -r -- "  printed to stdout."
  print
  _ztui_help_title "FLAGS"
  _ztui_help_flag "--title <text>" "window title (default: Tree)"
  print
  _ztui_help_keys \
    "${ZTUI_HELP_BOLD}Up / Down${ZTUI_HELP_RESET}   move" \
    "${ZTUI_HELP_BOLD}Right / Left${ZTUI_HELP_RESET} expand / collapse a node" \
    "${ZTUI_HELP_BOLD}Enter${ZTUI_HELP_RESET}       select and exit" \
    "${ZTUI_HELP_BOLD}a / d / r${ZTUI_HELP_RESET}    add / delete / rename a node" \
    "${ZTUI_HELP_BOLD}Esc${ZTUI_HELP_RESET}         cancel (status 130)"
  _ztui_help_exit_codes
  print -r -- "  ${ZTUI_HELP_DIM}printf '@/@home\\n@/log\\n@/pkg\\n' | ztui tree --title \"Subvolumes\"${ZTUI_HELP_RESET}"
  print
}

_ztui_help_form() {
  _ztui_help_title "ztui form — MULTI-FIELD COMPOSITE DIALOG"
  print -r -- "  ${ZTUI_HELP_BOLD}ztui form [--title <text>] <field specs...>${ZTUI_HELP_RESET}"
  print
  print -r -- "  Field specs are one per argument, in either of two forms:"
  print -r -- "  ${ZTUI_HELP_DIM}name=input:\"Full name\" admin=toggle:\"Admin user\" jobs=num:\"Jobs\"${ZTUI_HELP_RESET}"
  print -r -- "  ${ZTUI_HELP_DIM}name|input|Full name||-||-  (native: key|type|label|value|opts|min|max|step)${ZTUI_HELP_RESET}"
  print -r -- "  Types: ${ZTUI_HELP_BOLD}input${ZTUI_HELP_RESET}, ${ZTUI_HELP_BOLD}toggle${ZTUI_HELP_RESET}, ${ZTUI_HELP_BOLD}num${ZTUI_HELP_RESET}."
  print -r -- "  A fourth :Value segment sets the starting value."
  print -r -- "  Confirmed values are printed to stdout as key=value lines."
  print
  _ztui_help_title "FLAGS"
  _ztui_help_flag "--title <text>" "window title (default: Form)"
  print
  _ztui_help_keys \
    "${ZTUI_HELP_BOLD}Tab / Shift-Tab${ZTUI_HELP_RESET}  next / previous field" \
    "${ZTUI_HELP_BOLD}Enter${ZTUI_HELP_RESET}            confirm the form" \
    "${ZTUI_HELP_BOLD}Esc${ZTUI_HELP_RESET}              cancel (status 130)"
  _ztui_help_exit_codes
  print -r -- "  ${ZTUI_HELP_DIM}ztui form name=input:\"Full name\" admin=toggle:\"Admin user\"${ZTUI_HELP_RESET}"
  print
}

_ztui_help_run() {
  _ztui_help_title "ztui run — EXECUTE A DECLARATIVE .ztui FILE"
  print -r -- "  ${ZTUI_HELP_BOLD}ztui run <file.ztui>${ZTUI_HELP_RESET}"
  print
  print -r -- "  Runs a multi-screen wizard written in the .ztui declarative"
  print -r -- "  language (see docs/DSL_SPECIFICATION.md). Screens, widgets,"
  print -r -- "  variables and conditional navigation are all declared in"
  print -r -- "  the file — no Zsh boilerplate needed."
  print
  _ztui_help_exit_codes
  print -r -- "  ${ZTUI_HELP_DIM}ztui run installer.ztui${ZTUI_HELP_RESET}"
  print
}

_ztui_help_lint() {
  _ztui_help_title "ztui lint — VALIDATE A .ztui FILE OR PLUGIN"
  print -r -- "  ${ZTUI_HELP_BOLD}ztui lint <file.ztui>${ZTUI_HELP_RESET}"
  print
  print -r -- "  Checks a .ztui file (or a plugin manifest) for syntax and"
  print -r -- "  layout errors and prints them to stdout. Exits 0 when the"
  print -r -- "  file is clean, 1 when errors were found."
  print
  _ztui_help_exit_codes
  print -r -- "  ${ZTUI_HELP_DIM}ztui lint installer.ztui${ZTUI_HELP_RESET}"
  print
}

# ztui_help [mode] — print styled usage. No mode (or an unknown mode)
# prints the general overview; an unknown mode also names itself on
# stderr and returns 2.
ztui_help() {
  emulate -L zsh
  setopt localoptions
  local mode=${1:-}
  case $mode in
    ''|all|general) _ztui_help_general ;;
    infobox|msgbox) _ztui_help_msgbox ;;
    confirm) _ztui_help_confirm ;;
    multiselect) _ztui_help_multiselect ;;
    choose|radiolist) _ztui_help_choose ;;
    input|password) _ztui_help_input ;;
    numselect) _ztui_help_numselect ;;
    gauge|progress) _ztui_help_gauge ;;
    spin) _ztui_help_spin ;;
    tree) _ztui_help_tree ;;
    form) _ztui_help_form ;;
    run) _ztui_help_run ;;
    lint) _ztui_help_lint ;;
    *)
      print -u2 "ztui: unknown mode [$mode]"
      _ztui_help_general
      return 2
      ;;
  esac
  return 0
}
