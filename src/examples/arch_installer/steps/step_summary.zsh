# src/examples/arch_installer/steps/step_summary.zsh — Final review and confirmation (pure Zsh)
emulate -L zsh
setopt localoptions

if ! (( $+functions[_ztui_install_choose] )); then
  _ztui_step_here=${(%):-%x}
  _ztui_step_dir=${_ztui_step_here:h}
  [[ -r $_ztui_step_dir/../installer_main.zsh ]] && source "$_ztui_step_dir/../installer_main.zsh"
  unset _ztui_step_here _ztui_step_dir
fi

# ztui_install_step_summary — shows the full plan and asks for final
# confirmation. Returns 0 (confirmed, continue), 1 (cancel), 2 (back
# to the previous step to change something).
ztui_install_step_summary() {
  emulate -L zsh
  setopt localoptions
  local plan=''
  plan=$(ztui_install_plan_text)
  _ztui_install_info 'Install summary' "$plan"
  if _ztui_install_confirm 'Confirm installation plan' 'Is this plan correct? (In dry-run mode nothing is written to disk yet.)' 'yes'; then
    return 0
  fi
  if ! _ztui_install_choose 'Plan not confirmed' 'What would you like to do?' 'Go back and change answers' 'Abort the installer'; then
    return 1
  fi
  case ${ZTUI_INSTALL_CHOICE:-} in
    'Go back and change answers') return 2 ;;
    *) return 1 ;;
  esac
}
