# src/examples/arch_installer/steps/step_partitions.zsh — Root, /home, swap, zram/zswap (pure Zsh)
emulate -L zsh
setopt localoptions

if ! (( $+functions[_ztui_install_choose] )); then
  _ztui_step_here=${(%):-%x}
  _ztui_step_dir=${_ztui_step_here:h}
  [[ -r $_ztui_step_dir/../installer_main.zsh ]] && source "$_ztui_step_dir/../installer_main.zsh"
  unset _ztui_step_here _ztui_step_dir
fi

# ztui_install_step_partitions — returns 0 (continue), 1 (cancel), 2 (back).
ztui_install_step_partitions() {
  emulate -L zsh
  setopt localoptions
  local disk=${ZTUI_INSTALL[disk]:-}
  if ! _ztui_install_choose 'Root filesystem' 'Filesystem for /' 'btrfs' 'ext4' 'xfs' '« Back'; then
    return 1
  fi
  [[ ${ZTUI_INSTALL_CHOICE:-} == '« Back' ]] && return 2
  ZTUI_INSTALL[root_fs]=${ZTUI_INSTALL_CHOICE:-btrfs}
  if ! _ztui_install_choose 'Root size' 'How much of the disk should / take?' 'rest' '30G' '50G' '100G'; then
    return 1
  fi
  ZTUI_INSTALL[root_size]=${ZTUI_INSTALL_CHOICE:-rest}
  # --- separate /home ------------------------------------------------------
  if ! _ztui_install_choose 'Separate /home' 'Where should /home live?' 'Btrfs subvolume' 'Dedicated partition (same disk)' 'Separate block device' 'No separate /home'; then
    return 1
  fi
  case ${ZTUI_INSTALL_CHOICE:-} in
    'Btrfs subvolume') ZTUI_INSTALL[home_mode]=subvolume ;;
    'Dedicated partition (same disk)')
      ZTUI_INSTALL[home_mode]=partition
      if ! _ztui_install_input 'Home partition' 'Size for the /home partition (e.g. 50G)' '50G'; then
        return 1
      fi
      ZTUI_INSTALL[home_size]=${ZTUI_INSTALL_INPUT:-50G}
      ;;
    'Separate block device')
      ZTUI_INSTALL[home_mode]=device
      if ! _ztui_install_input 'Home device' 'Device for /home (e.g. /dev/sdb)' ''; then
        return 1
      fi
      ZTUI_INSTALL[home_device]=${ZTUI_INSTALL_INPUT:-}
      ;;
    *) ZTUI_INSTALL[home_mode]=none ;;
  esac
  # --- swap ---------------------------------------------------------------
  if ! _ztui_install_choose 'Swap' 'How should swap be provided?' 'Dedicated @swap Btrfs subvolume' 'Swapfile' 'Dedicated swap partition' 'No swap'; then
    return 1
  fi
  case ${ZTUI_INSTALL_CHOICE:-} in
    'Dedicated @swap Btrfs subvolume') ZTUI_INSTALL[swap_mode]=subvolume ;;
    'Swapfile') ZTUI_INSTALL[swap_mode]=file ;;
    'Dedicated swap partition') ZTUI_INSTALL[swap_mode]=partition ;;
    *) ZTUI_INSTALL[swap_mode]=none ;;
  esac
  if [[ ${ZTUI_INSTALL[swap_mode]} != none ]]; then
    if ! _ztui_install_choose 'Swap size' 'Swap size' '4G' '8G' '16G' '32G'; then
      return 1
    fi
    ZTUI_INSTALL[swap_size]=${ZTUI_INSTALL_CHOICE:-4G}
  fi
  # --- zram / zswap ---------------------------------------------------------
  if _ztui_install_confirm 'zram' 'Enable zram (compressed RAM swap)?' 'yes'; then
    ZTUI_INSTALL[zram]=yes
    if ! _ztui_install_num 'zram size' 'zram size as a percentage of RAM (0-100)' 0 100 50; then
      return 1
    fi
    ZTUI_INSTALL[zram_ratio]=${ZTUI_INSTALL_INPUT:-50}
    if ! _ztui_install_choose 'zram algorithm' 'zram compression algorithm' 'zstd' 'lz4' 'lzo'; then
      return 1
    fi
    ZTUI_INSTALL[zram_algo]=${ZTUI_INSTALL_CHOICE:-zstd}
  else
    ZTUI_INSTALL[zram]=no
  fi
  if _ztui_install_confirm 'zswap' 'Enable zswap (compressed swap pool) instead of/in addition to zram?' 'no'; then
    ZTUI_INSTALL[zswap]=yes
  else
    ZTUI_INSTALL[zswap]=no
  fi
  return 0
}
