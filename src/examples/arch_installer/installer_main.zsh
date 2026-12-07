# src/examples/arch_installer/installer_main.zsh — Calamares-inspired Arch installer wizard (pure Zsh)
emulate -L zsh
setopt localoptions

# Wizard state machine over the 9 step files in steps/. Dry-run by
# default: the wizard only prints the install plan and script to stdout.
# With --apply it additionally WRITES the plan files (install.sh,
# manifest.json, plan.txt) into a directory (default ./ztui-install-plan).
# --apply never partitions, formats or installs anything itself: the
# generated install.sh must be reviewed and run by hand as root on the
# target machine. Steps return 0 (continue), 1 (cancel), 2 (back).
# Interactive helpers (_ztui_install_choose/multi/input/num/confirm/info)
# use the widget + event-loop stack when it is loaded, and a plain-text
# fallback driver (reading from /dev/tty, else stdin) otherwise.

typeset -g -A ZTUI_INSTALL
typeset -g ZTUI_INSTALL_CHOICE=''
typeset -g -a ZTUI_INSTALL_CHOICES
typeset -g ZTUI_INSTALL_INPUT=''
typeset -g ZTUI_INSTALL_APPLY=0
typeset -g ZTUI_INSTALL_PLAN_DIR='./ztui-install-plan'

# _ztui_install_load_all — source config_generator.zsh and the 9 steps.
_ztui_install_load_all() {
  emulate -L zsh
  setopt localoptions
  local here=${(%):-%x}
  local dir=${here:h}
  local -a candidates=()
  candidates=( "$dir" "$ZTUI_ROOT/src/examples/arch_installer" )
  local base='' f=''
  for base in "${candidates[@]}"; do
    [[ -r $base/config_generator.zsh ]] && source "$base/config_generator.zsh"
    for f in disk_select partitions btrfs_layout kernel_cpu gpu_drivers performance aur_repos desktops summary; do
      [[ -r $base/steps/step_$f.zsh ]] && source "$base/steps/step_$f.zsh"
    done
  done
  return 0
}

# _ztui_install_read — read one answer line into ZTUI_INSTALL_READ.
# Reads fd 0 directly (never via a /dev/stdin redirect: reopening a
# regular file would restart it at offset 0 and repeat the first line).
# Falls back to /dev/tty when stdin is not a terminal but one exists.
typeset -g ZTUI_INSTALL_READ=''
_ztui_install_read() {
  emulate -L zsh
  setopt localoptions
  local fd=''
  ZTUI_INSTALL_READ=''
  if [[ -t 0 ]]; then
    IFS= read -r ZTUI_INSTALL_READ || return 1
  elif { exec {fd}< /dev/tty; } 2>/dev/null; then
    exec {fd}<&-
    IFS= read -r ZTUI_INSTALL_READ </dev/tty || return 1
  else
    IFS= read -r ZTUI_INSTALL_READ || return 1
  fi
  return 0
}

# _ztui_install_widget <class> <id> <title> [key=value ...] — run one
# widget through zobj_new + ztui_event_loop. Sets ZTUI_RESULT and
# returns the event loop status. Only called when the widget stack exists.
# Props are passed to zobj_new at construction time (widgets read
# items/min/max/password/... in their constructors); list values must
# be newline-joined.
_ztui_install_widget() {
  emulate -L zsh
  setopt localoptions
  local class=$1 id=$2 title=$3
  shift 3
  zobj_new "$class" "$id" "title=$title" "$@" || return 1
  ztui_event_loop "$id"
  local rc=$?
  zobj_destroy "$id" 2>/dev/null || true
  return $rc
}

# _ztui_install_choose <title> <prompt> <items...> — single selection.
# Sets ZTUI_INSTALL_CHOICE; returns 0 on a choice, 1 on cancel.
_ztui_install_choose() {
  emulate -L zsh
  setopt localoptions
  local title=$1 prompt=$2
  shift 2
  local -a items=()
  items=( "$@" )
  ZTUI_INSTALL_CHOICE=''
  if (( $+functions[zobj_new] && $+functions[ztui_event_loop] )); then
    # SingleSelectWidget splits `items` on newlines; the prompt goes
    # into the window title (the widget has no prompt prop).
    local joined="${(F)items}"
    _ztui_install_widget SingleSelectWidget "install_choose" "$title — $prompt" "items=$joined"
    case $ZTUI_RESULT in
      select:*)
        ZTUI_INSTALL_CHOICE=${ZTUI_RESULT#select:}
        return 0
        ;;
      *) return 1 ;;
    esac
  fi
  print -u2 -- "[$title] $prompt"
  local -i n=0
  for (( n = 1; n <= ${#items}; n++ )); do
    print -u2 -- "  $n) ${items[$n]}"
  done
  print -u2 -- "  (enter a number, empty to cancel)"
  local answer=''
  _ztui_install_read || true
  answer=$ZTUI_INSTALL_READ
  if [[ $answer =~ '^[0-9]+$' ]] && (( answer >= 1 && answer <= ${#items} )); then
    ZTUI_INSTALL_CHOICE=${items[$answer]}
    return 0
  fi
  return 1
}

# _ztui_install_multi <title> <prompt> <items...> — multiple selection.
# Sets ZTUI_INSTALL_CHOICES; returns 0 (empty selection is allowed).
_ztui_install_multi() {
  emulate -L zsh
  setopt localoptions
  local title=$1 prompt=$2
  shift 2
  local -a items=()
  items=( "$@" )
  ZTUI_INSTALL_CHOICES=()
  if (( $+functions[zobj_new] && $+functions[ztui_event_loop] )); then
    # MultiSelectWidget splits `items` on newlines and joins its
    # result with the `separator` prop (default "\n").
    local joined="${(F)items}"
    _ztui_install_widget MultiSelectWidget "install_multi" "$title — $prompt" "items=$joined" "separator=, "
    case $ZTUI_RESULT in
      select:*)
        local rest=${ZTUI_RESULT#select:}
        if [[ -n $rest ]]; then
          ZTUI_INSTALL_CHOICES=( "${(@s:, :)rest}" )
        fi
        return 0
        ;;
      cancel) return 1 ;;
      *) return 0 ;;
    esac
  fi
  print -u2 -- "[$title] $prompt"
  local -i n=0
  for (( n = 1; n <= ${#items}; n++ )); do
    print -u2 -- "  $n) ${items[$n]}"
  done
  print -u2 -- "  (enter space-separated numbers, empty for none)"
  local answer=''
  _ztui_install_read || true
  answer=$ZTUI_INSTALL_READ
  local -a nums=()
  nums=( ${(s: :)answer} )
  # NB: use a string loop variable here — assigning a non-numeric token
  # such as "America/Regina" to the integer loop variable n above would
  # evaluate it as arithmetic (a division) and abort the script.
  local m=''
  for m in "${nums[@]}"; do
    [[ $m =~ '^[0-9]+$' ]] && (( m >= 1 && m <= ${#items} )) && ZTUI_INSTALL_CHOICES+=( "${items[$m]}" )
  done
  return 0
}

# _ztui_install_input <title> <prompt> [default] — free text input.
# Sets ZTUI_INSTALL_INPUT; returns 0 (empty input is allowed).
_ztui_install_input() {
  emulate -L zsh
  setopt localoptions
  local title=$1 prompt=$2 default=${3:-}
  ZTUI_INSTALL_INPUT=''
  if (( $+functions[zobj_new] && $+functions[ztui_event_loop] )); then
    # InputBoxWidget shows `label` above the field and seeds the
    # buffer from `value`.
    _ztui_install_widget InputBoxWidget "install_input" "$title" "label=$prompt" "value=$default"
    case $ZTUI_RESULT in
      select:*)
        ZTUI_INSTALL_INPUT=${ZTUI_RESULT#select:}
        return 0
        ;;
      *) return 1 ;;
    esac
  fi
  if [[ -n $default ]]; then
    print -u2 -- "[$title] $prompt [$default]"
  else
    print -u2 -- "[$title] $prompt"
  fi
  local answer=''
  _ztui_install_read || true
  answer=$ZTUI_INSTALL_READ
  [[ -z $answer ]] && answer=$default
  ZTUI_INSTALL_INPUT=$answer
  return 0
}

# _ztui_install_num <title> <prompt> <min> <max> <default> — numeric input.
# Sets ZTUI_INSTALL_INPUT; returns 0, or 1 on a non-numeric answer.
_ztui_install_num() {
  emulate -L zsh
  setopt localoptions
  local title=$1 prompt=$2 min=$3 max=$4 default=${5:-0}
  ZTUI_INSTALL_INPUT=''
  if (( $+functions[zobj_new] && $+functions[ztui_event_loop] )); then
    _ztui_install_widget NumSelectWidget "install_num" "$title — $prompt" "min=$min" "max=$max" "step=1" "value=$default"
    case $ZTUI_RESULT in
      select:*)
        ZTUI_INSTALL_INPUT=${ZTUI_RESULT#select:}
        return 0
        ;;
      *) return 1 ;;
    esac
  fi
  print -u2 -- "[$title] $prompt [$min-$max, default $default]"
  local answer=''
  _ztui_install_read || true
  answer=$ZTUI_INSTALL_READ
  [[ -z $answer ]] && answer=$default
  if ! [[ $answer =~ '^-?[0-9]+$' ]]; then
    print -u2 -- "ztui: '$answer' is not a number"
    return 1
  fi
  (( answer < min )) && answer=$min
  (( answer > max )) && answer=$max
  ZTUI_INSTALL_INPUT=$answer
  return 0
}

# _ztui_install_confirm <title> <prompt> [default-yes|default-no] —
# returns 0 for yes, 1 for no.
_ztui_install_confirm() {
  emulate -L zsh
  setopt localoptions
  local title=$1 prompt=$2 default=${3:-no}
  if (( $+functions[zobj_new] && $+functions[ztui_event_loop] )); then
    local default_no=0
    [[ $default == no ]] && default_no=1
    # ConfirmWidget shows `message` and returns select:yes/no/cancel.
    _ztui_install_widget ConfirmWidget "install_confirm" "$title" "message=$prompt" "default_no=$default_no"
    case $ZTUI_RESULT in
      select:yes) return 0 ;;
      select:no|select:cancel|cancel) return 1 ;;
      *) return 1 ;;
    esac
  fi
  local hint='y/N'
  [[ $default == yes ]] && hint='Y/n'
  print -u2 -- "[$title] $prompt [$hint]"
  local answer=''
  _ztui_install_read || true
  answer=$ZTUI_INSTALL_READ
  case ${(L)answer} in
    y|yes) return 0 ;;
    n|no) return 1 ;;
    '') [[ $default == yes ]] && return 0 || return 1 ;;
    *) return 1 ;;
  esac
}

# _ztui_install_info <title> <text> — show a message, wait for Enter.
_ztui_install_info() {
  emulate -L zsh
  setopt localoptions
  local title=$1 text=$2
  if (( $+functions[zobj_new] && $+functions[ztui_event_loop] )); then
    _ztui_install_widget MsgBoxWidget "install_info" "$title" "text=$text"
    return 0
  fi
  print -u2 -- "[$title]"
  print -u2 -- "$text"
  print -u2 -- "(press Enter to continue)"
  _ztui_install_read || true
  return 0
}

# _ztui_install_help — print usage for the installer.
_ztui_install_help() {
  emulate -L zsh
  setopt localoptions
  print -r -- 'Usage: ztui-installer [--apply] [--plan-dir <dir>] [--help]'
  print -r -- ''
  print -r -- '  Calamares-inspired Arch Linux installer, powered by ztui widgets.'
  print -r -- '  Dry-run by default: prints the install plan and the generated'
  print -r -- '  install script to stdout and writes nothing to disk.'
  print -r -- '  --apply           also write install.sh, manifest.json and plan.txt'
  print -r -- '                    into the plan directory (default ./ztui-install-plan).'
  print -r -- '  --plan-dir <dir>  directory for the plan files with --apply.'
  print -r -- '  --help            show this help.'
  print -r -- ''
  print -r -- '  --apply does NOT partition, format or install anything. The generated'
  print -r -- '  install.sh must be reviewed and run by hand as root on the target.'
  print -r -- '  Exit codes: 0 done, 1 cancelled, 2 help.'
}

# ztui_installer_main [args] — run the wizard.
ztui_installer_main() {
  emulate -L zsh
  setopt localoptions
  local -a args=()
  args=( "$@" )
  ZTUI_INSTALL_APPLY=0
  ZTUI_INSTALL_PLAN_DIR='./ztui-install-plan'
  local -i i=0
  for (( i = 1; i <= ${#args}; i++ )); do
    case ${args[$i]} in
      --apply) ZTUI_INSTALL_APPLY=1 ;;
      --plan-dir)
        (( i++ ))
        ZTUI_INSTALL_PLAN_DIR=${args[$i]:-./ztui-install-plan}
        ;;
      --help|-h)
        _ztui_install_help
        return 2
        ;;
      *)
        print -u2 -- "ztui: unknown installer option '${args[$i]}'"
        _ztui_install_help
        return 2
        ;;
    esac
  done
  _ztui_install_load_all
  (( $+functions[ztui_install_state_defaults] )) && ztui_install_state_defaults
  local -a step_fns=()
  step_fns=(
    ztui_install_step_disk_select
    ztui_install_step_partitions
    ztui_install_step_btrfs_layout
    ztui_install_step_kernel_cpu
    ztui_install_step_gpu_drivers
    ztui_install_step_performance
    ztui_install_step_aur_repos
    ztui_install_step_desktops
    ztui_install_step_summary
  )
  local -a step_names=()
  step_names=(
    'Disk selection' 'Partitions' 'Btrfs layout' 'Kernel & CPU'
    'GPU drivers' 'Performance' 'AUR & repos' 'Desktops' 'Summary'
  )
  local -i current=1 total=${#step_fns}
  while (( current >= 1 && current <= total )); do
    print -u2 -- "--- Step $current/$total: ${step_names[$current]} ---"
    ${step_fns[$current]}
    local rc=$?
    case $rc in
      0) (( current++ )) ;;
      2) (( current-- )); (( current < 1 )) && current=1 ;;
      *)
        if _ztui_install_confirm 'Abort installer' 'Abort the installation wizard?' 'no'; then
          print -u2 -- 'Installer aborted. Nothing was written to disk.'
          return 1
        fi
        ;;
    esac
  done
  # All steps confirmed.
  if (( ZTUI_INSTALL_APPLY )); then
    ztui_install_generate "$ZTUI_INSTALL_PLAN_DIR"
    local gen_rc=$?
    if (( gen_rc != 0 )); then
      return 1
    fi
    print -r -- "Plan written to $ZTUI_INSTALL_PLAN_DIR (review install.sh before running it as root)."
  else
    ztui_install_plan_text
    print -r -- ''
    ztui_install_script
  fi
  return 0
}
