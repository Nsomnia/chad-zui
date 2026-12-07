# src/examples/arch_installer/steps/step_disk_select.zsh — Target disk, partition table, LUKS (pure Zsh)
emulate -L zsh
setopt localoptions

# Interactive helpers (_ztui_install_choose et al.) live in
# installer_main.zsh; source it when this file is used standalone.
if ! (( $+functions[_ztui_install_choose] )); then
  _ztui_step_here=${(%):-%x}
  _ztui_step_dir=${_ztui_step_here:h}
  [[ -r $_ztui_step_dir/../installer_main.zsh ]] && source "$_ztui_step_dir/../installer_main.zsh"
  unset _ztui_step_here _ztui_step_dir
fi

# ztui_install_step_disk_select — returns 0 (continue), 1 (cancel), 2 (back).
# Disk candidates come from stdin piped through ztui_pipe_read (e.g.
# `lsblk -d -n -o NAME,SIZE,MODEL | ztui ...`); when nothing was piped,
# the step offers manual entry instead of failing.
ztui_install_step_disk_select() {
  emulate -L zsh
  setopt localoptions
  local -a candidates=()
  candidates=()
  if (( $+functions[ztui_pipe_read] )); then
    ztui_pipe_read
    local line='' first=''
    for line in "${ZTUI_PIPE_ITEMS[@]}"; do
      first=${line%% *}
      [[ -z $first ]] && continue
      # Only block-device names become candidates (lspci lines in a
      # shared pipe must not turn into /dev/00:02.0).
      case $first in
        /dev/*) candidates+=( "$first" ) ;;
        sd[a-z]*|nvme[0-9]*n[0-9]*|vd[a-z]*|hd[a-z]*|mmcblk[0-9]*)
          candidates+=( "/dev/$first" )
          ;;
      esac
    done
  fi
  local -a items=()
  items=( "${candidates[@]}" 'Enter a device manually' )
  if ! _ztui_install_choose 'Disk selection' 'Select the target disk (ALL DATA ON IT WILL BE ERASED)' "${items[@]}"; then
    return 1
  fi
  local disk=${ZTUI_INSTALL_CHOICE:-}
  if [[ $disk == 'Enter a device manually' ]]; then
    if ! _ztui_install_input 'Disk selection' 'Device path (e.g. /dev/sda or /dev/nvme0n1)' '/dev/sda'; then
      return 1
    fi
    disk=${ZTUI_INSTALL_INPUT:-}
  fi
  if [[ $disk != /dev/* ]]; then
    print -u2 -- "ztui: '$disk' does not look like a device path (expected /dev/...)"
    return 1
  fi
  ZTUI_INSTALL[disk]=$disk
  if ! _ztui_install_choose 'Partition table' 'Partition table scheme' 'gpt' 'mbr'; then
    return 1
  fi
  ZTUI_INSTALL[part_table]=${ZTUI_INSTALL_CHOICE:-gpt}
  if _ztui_install_confirm 'Encryption' 'Encrypt the root partition with LUKS2?' 'no'; then
    ZTUI_INSTALL[luks]=yes
  else
    ZTUI_INSTALL[luks]=no
  fi
  return 0
}
