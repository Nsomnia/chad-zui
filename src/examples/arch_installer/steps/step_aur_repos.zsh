# src/examples/arch_installer/steps/step_aur_repos.zsh — Unofficial repos and AUR helpers (pure Zsh)
emulate -L zsh
setopt localoptions

if ! (( $+functions[_ztui_install_choose] )); then
  _ztui_step_here=${(%):-%x}
  _ztui_step_dir=${_ztui_step_here:h}
  [[ -r $_ztui_step_dir/../installer_main.zsh ]] && source "$_ztui_step_dir/../installer_main.zsh"
  unset _ztui_step_here _ztui_step_dir
fi

# ztui_install_step_aur_repos — returns 0 (continue), 1 (cancel), 2 (back).
ztui_install_step_aur_repos() {
  emulate -L zsh
  setopt localoptions
  if ! _ztui_install_multi 'Unofficial repositories' 'Select unofficial binary repositories (space-separated numbers)' 'Chaotic-AUR' 'CachyOS' 'EndeavourOS' 'None'; then
    return 1
  fi
  local -a picked=()
  picked=()
  local r=''
  for r in "${ZTUI_INSTALL_CHOICES[@]}"; do
    [[ $r == None ]] && continue
    picked+=( "$r" )
  done
  ZTUI_INSTALL[aur_repos]="${(j:,:)picked}"
  if ! _ztui_install_choose 'AUR helper' 'Select the AUR helper to install' 'paru' 'yay' 'pikaur' 'None'; then
    return 1
  fi
  case ${ZTUI_INSTALL_CHOICE:-} in
    None) ZTUI_INSTALL[aur_helper]=none ;;
    *) ZTUI_INSTALL[aur_helper]=${ZTUI_INSTALL_CHOICE:-paru} ;;
  esac
  return 0
}
