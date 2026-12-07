# src/examples/arch_installer/steps/step_gpu_drivers.zsh — GPU detection and driver stack (pure Zsh)
emulate -L zsh
setopt localoptions

if ! (( $+functions[_ztui_install_choose] )); then
  _ztui_step_here=${(%):-%x}
  _ztui_step_dir=${_ztui_step_here:h}
  [[ -r $_ztui_step_dir/../installer_main.zsh ]] && source "$_ztui_step_dir/../installer_main.zsh"
  unset _ztui_step_here _ztui_step_dir
fi

# ztui_install_step_gpu_drivers — returns 0 (continue), 1 (cancel), 2 (back).
# GPU candidates come from stdin piped through ztui_pipe_read (e.g.
# `lspci | ztui ...`); when nothing was piped, the step offers the
# well-known vendors for manual selection instead of failing.
ztui_install_step_gpu_drivers() {
  emulate -L zsh
  setopt localoptions
  local -a candidates=()
  candidates=()
  if (( $+functions[ztui_pipe_read] )); then
    ztui_pipe_read
    local line=''
    for line in "${ZTUI_PIPE_ITEMS[@]}"; do
      case $line in
        *'VGA compatible controller'*|*'3D controller'*|*'Display controller'*)
          candidates+=( "${line#*: }" )
          ;;
      esac
    done
  fi
  if (( ${#candidates} == 0 )); then
    candidates=( 'NVIDIA GPU' 'AMD Radeon GPU' 'Intel GPU' 'No dedicated GPU / virtual machine' )
  fi
  if ! _ztui_install_choose 'GPU detection' 'Select the GPU in this machine' "${candidates[@]}" 'Enter GPU manually'; then
    return 1
  fi
  local gpu=${ZTUI_INSTALL_CHOICE:-}
  if [[ $gpu == 'Enter GPU manually' ]]; then
    if ! _ztui_install_input 'GPU' 'Describe the GPU (e.g. NVIDIA RTX 4070)' ''; then
      return 1
    fi
    gpu=${ZTUI_INSTALL_INPUT:-}
  fi
  ZTUI_INSTALL[gpu]=$gpu
  local -a drivers=()
  drivers=()
  case $gpu in
    *NVIDIA*|*Nvidia*|*nvidia*)
      drivers=( 'nvidia-open (open kernel modules, recommended)' 'nvidia-dkms (proprietary, DKMS)' 'nouveau (open-source)' )
      ;;
    *AMD*|*Radeon*|*radeon*)
      drivers=( 'mesa + vulkan-radeon (open-source)' 'mesa only' )
      ;;
    *Intel*)
      drivers=( 'mesa + intel-media-driver (open-source)' 'mesa only' )
      ;;
    *)
      drivers=( 'mesa (generic open-source)' 'No GPU driver' )
      ;;
  esac
  if ! _ztui_install_choose 'GPU driver stack' "Driver stack for: $gpu" "${drivers[@]}"; then
    return 1
  fi
  case ${ZTUI_INSTALL_CHOICE:-} in
    *nvidia-open*) ZTUI_INSTALL[gpu_driver]=nvidia-open ;;
    *nvidia-dkms*) ZTUI_INSTALL[gpu_driver]=nvidia-dkms ;;
    *nouveau*) ZTUI_INSTALL[gpu_driver]=nouveau ;;
    *vulkan-radeon*) ZTUI_INSTALL[gpu_driver]=vulkan-radeon ;;
    *intel-media-driver*) ZTUI_INSTALL[gpu_driver]=intel-media-driver ;;
    *mesa*) ZTUI_INSTALL[gpu_driver]=mesa ;;
    *) ZTUI_INSTALL[gpu_driver]=none ;;
  esac
  return 0
}
