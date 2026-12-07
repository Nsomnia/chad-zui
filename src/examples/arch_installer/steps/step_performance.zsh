# src/examples/arch_installer/steps/step_performance.zsh — makepkg.conf, compiler cache, sysctl (pure Zsh)
emulate -L zsh
setopt localoptions

if ! (( $+functions[_ztui_install_choose] )); then
  _ztui_step_here=${(%):-%x}
  _ztui_step_dir=${_ztui_step_here:h}
  [[ -r $_ztui_step_dir/../installer_main.zsh ]] && source "$_ztui_step_dir/../installer_main.zsh"
  unset _ztui_step_here _ztui_step_dir
fi

# ztui_install_step_performance — returns 0 (continue), 1 (cancel), 2 (back).
ztui_install_step_performance() {
  emulate -L zsh
  setopt localoptions
  if ! _ztui_install_choose 'CPU optimization' 'Target microarchitecture for -march' 'native' 'x86-64-v4' 'x86-64-v3' 'x86-64-v2' 'generic'; then
    return 1
  fi
  ZTUI_INSTALL[march]=${ZTUI_INSTALL_CHOICE:-x86-64-v3}
  if [[ ${ZTUI_INSTALL[march]} == native ]]; then
    ZTUI_INSTALL[march]=native
  fi
  if ! _ztui_install_num 'MAKEFLAGS' 'Parallel make jobs (1-256; 0 = all cores via $(nproc))' 0 256 0; then
    return 1
  fi
  local jobs=${ZTUI_INSTALL_INPUT:-0}
  if [[ $jobs == 0 ]]; then
    ZTUI_INSTALL[makeflags]='-j$(nproc)'
  else
    ZTUI_INSTALL[makeflags]="-j$jobs"
  fi
  if _ztui_install_confirm 'Link-Time Optimization' 'Enable LTO in makepkg.conf?' 'yes'; then
    ZTUI_INSTALL[lto]=yes
  else
    ZTUI_INSTALL[lto]=no
  fi
  if _ztui_install_confirm 'sccache' 'Install and configure sccache (shared compiler cache, Rust/C++)?' 'no'; then
    ZTUI_INSTALL[sccache]=yes
  else
    ZTUI_INSTALL[sccache]=no
  fi
  if _ztui_install_confirm 'ccache' 'Install and configure ccache for makepkg?' 'yes'; then
    ZTUI_INSTALL[ccache]=yes
  else
    ZTUI_INSTALL[ccache]=no
  fi
  if ! _ztui_install_multi 'sysctl profiles' 'Select /etc/sysctl.d profiles (space-separated numbers)' 'vm-swappiness-10 (low swappiness)' 'bbr (BBR TCP congestion control)' 'gaming (inotify watches, max_map_count)' 'low-latency (low dirty ratios)'; then
    return 1
  fi
  local -a picked=()
  picked=()
  local p=''
  for p in "${ZTUI_INSTALL_CHOICES[@]}"; do
    picked+=( "${p%% *}" )
  done
  ZTUI_INSTALL[sysctl]="${(j:,:)picked}"
  return 0
}
