# src/examples/arch_installer/steps/step_desktops.zsh — Desktops, window managers, display manager (pure Zsh)
emulate -L zsh
setopt localoptions

if ! (( $+functions[_ztui_install_choose] )); then
  _ztui_step_here=${(%):-%x}
  _ztui_step_dir=${_ztui_step_here:h}
  [[ -r $_ztui_step_dir/../installer_main.zsh ]] && source "$_ztui_step_dir/../installer_main.zsh"
  unset _ztui_step_here _ztui_step_dir
fi

# ztui_install_step_desktops — returns 0 (continue), 1 (cancel), 2 (back).
ztui_install_step_desktops() {
  emulate -L zsh
  setopt localoptions
  if ! _ztui_install_multi 'Desktop environments' 'Select desktops / window managers (space-separated numbers)' 'KDE Plasma' 'GNOME' 'Hyprland' 'Sway' 'Cosmic' 'XFCE' 'i3'; then
    return 1
  fi
  local -a picked=()
  picked=( "${ZTUI_INSTALL_CHOICES[@]}" )
  if (( ${#picked} == 0 )); then
    picked=( 'KDE Plasma' )
  fi
  ZTUI_INSTALL[desktops]="${(j:,:)picked}"
  if ! _ztui_install_choose 'Display manager' 'Select the display manager' 'sddm' 'gdm' 'ly' 'None (start from the console)'; then
    return 1
  fi
  case ${ZTUI_INSTALL_CHOICE:-} in
    'None (start from the console)') ZTUI_INSTALL[dm]=none ;;
    *) ZTUI_INSTALL[dm]=${ZTUI_INSTALL_CHOICE:-sddm} ;;
  esac
  if ! _ztui_install_input 'Hostname' 'Hostname for the new system' 'arch-chad'; then
    return 1
  fi
  ZTUI_INSTALL[hostname]=${ZTUI_INSTALL_INPUT:-arch-chad}
  if ! _ztui_install_input 'Username' 'Primary user account name' 'chad'; then
    return 1
  fi
  ZTUI_INSTALL[username]=${ZTUI_INSTALL_INPUT:-chad}
  if ! _ztui_install_input 'Timezone' 'Timezone (e.g. America/Regina)' 'UTC'; then
    return 1
  fi
  ZTUI_INSTALL[timezone]=${ZTUI_INSTALL_INPUT:-UTC}
  return 0
}
