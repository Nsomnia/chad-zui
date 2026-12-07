# src/examples/arch_installer/steps/step_kernel_cpu.zsh — Kernel, microcode, CPU tuning (pure Zsh)
emulate -L zsh
setopt localoptions

if ! (( $+functions[_ztui_install_choose] )); then
  _ztui_step_here=${(%):-%x}
  _ztui_step_dir=${_ztui_step_here:h}
  [[ -r $_ztui_step_dir/../installer_main.zsh ]] && source "$_ztui_step_dir/../installer_main.zsh"
  unset _ztui_step_here _ztui_step_dir
fi

# _ztui_install_cpu_vendor — print the CPU vendor from /proc/cpuinfo.
# Reads with the builtin `read` (zsh/mapfile cannot mmap /proc files,
# which report size 0). Empty + return 1 when unavailable.
_ztui_install_cpu_vendor() {
  emulate -L zsh
  setopt localoptions
  [[ -r /proc/cpuinfo ]] || return 1
  local line=''
  while IFS= read -r line; do
    case $line in
      'vendor_id'*)
        print -r -- "${line#*: }"
        return 0
        ;;
    esac
  done < /proc/cpuinfo
  return 1
}

# ztui_install_step_kernel_cpu — returns 0 (continue), 1 (cancel), 2 (back).
ztui_install_step_kernel_cpu() {
  emulate -L zsh
  setopt localoptions
  if ! _ztui_install_multi 'Kernel selection' 'Select kernels (space-separated numbers)' 'linux' 'linux-lts' 'linux-zen' 'linux-hardened' 'linux-cachyos'; then
    return 1
  fi
  local -a picked=()
  picked=( "${ZTUI_INSTALL_CHOICES[@]}" )
  if (( ${#picked} == 0 )); then
    picked=( linux )
  fi
  ZTUI_INSTALL[kernels]="${(j:,:)picked}"
  local vendor=''
  vendor=$(_ztui_install_cpu_vendor 2>/dev/null) || vendor=''
  local micro_default=auto
  case $vendor in
    *Intel*) micro_default=intel-ucode ;;
    *AMD*) micro_default=amd-ucode ;;
  esac
  if ! _ztui_install_choose 'CPU microcode' "CPU vendor detected: ${vendor:-unknown}" 'auto' 'intel-ucode' 'amd-ucode' 'none'; then
    return 1
  fi
  ZTUI_INSTALL[microcode]=${ZTUI_INSTALL_CHOICE:-$micro_default}
  if [[ ${ZTUI_INSTALL[microcode]} == auto ]]; then
    ZTUI_INSTALL[microcode]=$micro_default
  fi
  if ! _ztui_install_choose 'CPU governor' 'Default CPU frequency governor' 'performance' 'powersave' 'ondemand' 'schedutil'; then
    return 1
  fi
  ZTUI_INSTALL[cpu_governor]=${ZTUI_INSTALL_CHOICE:-performance}
  return 0
}
