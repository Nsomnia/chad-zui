# src/examples/arch_installer/config_generator.zsh — Emits install script + JSON manifest (pure Zsh)
emulate -L zsh
setopt localoptions

# State lives in the global assoc ZTUI_INSTALL (filled by the wizard
# steps in src/examples/arch_installer/steps/, or by
# ztui_install_state_defaults below). Keys:
#   disk part_table luks root_fs root_size home_mode home_device home_size
#   swap_mode swap_size zram zram_ratio zram_algo zswap
#   btrfs_subvols (comma list) btrfs_opts
#   kernels (comma list) microcode cpu_governor
#   gpu gpu_driver march makeflags lto sccache ccache sysctl (comma list)
#   aur_repos (comma list) aur_helper desktops (comma list) dm
#   hostname username timezone locale
# ztui_install_manifest_json / ztui_install_plan_text /
# ztui_install_script print to stdout. ztui_install_generate <dir>
# writes install.sh, manifest.json and plan.txt into <dir> (the only
# function in this file that touches the filesystem).

typeset -g -A ZTUI_INSTALL

# ztui_install_state_defaults — fill ZTUI_INSTALL with sane defaults
# for any key not already set. Safe to call repeatedly.
ztui_install_state_defaults() {
  emulate -L zsh
  setopt localoptions
  local -A defaults=()
  defaults=(
    disk '' part_table gpt luks no root_fs btrfs root_size rest
    home_mode subvolume home_device '' home_size ''
    swap_mode subvolume swap_size 4G
    zram yes zram_ratio 50 zram_algo zstd zswap no
    btrfs_subvols '@,@home,@log,@pkg,@snapshots'
    btrfs_opts 'compress=zstd:1,noatime,ssd,discard=async'
    kernels 'linux' microcode auto cpu_governor performance
    gpu '' gpu_driver '' march 'x86-64-v3' makeflags '' lto yes
    sccache no ccache yes sysctl 'vm-swappiness-10,bbr'
    aur_repos '' aur_helper paru
    desktops 'KDE Plasma' dm sddm
    hostname 'arch-chad' username 'chad' timezone 'UTC' locale 'en_US.UTF-8'
  )
  local k=''
  for k in "${(@k)defaults}"; do
    [[ -z ${ZTUI_INSTALL[$k]:-} ]] && ZTUI_INSTALL[$k]=${defaults[$k]}
  done
  # MAKEFLAGS defaults to all cores; the script computes it at run time.
  [[ -z ${ZTUI_INSTALL[makeflags]:-} ]] && ZTUI_INSTALL[makeflags]='-j$(nproc)'
  return 0
}

# _ztui_install_get <key> [default] — print a state value or a default.
_ztui_install_get() {
  emulate -L zsh
  setopt localoptions
  print -r -- "${ZTUI_INSTALL[$1]:-${2:-}}"
}

# _ztui_install_csv <key> — split a comma list state value into ZTUI_INSTALL_LIST.
typeset -g -a ZTUI_INSTALL_LIST
_ztui_install_csv() {
  emulate -L zsh
  setopt localoptions
  local val=${ZTUI_INSTALL[$1]:-}
  if [[ -z $val ]]; then
    ZTUI_INSTALL_LIST=()
  else
    ZTUI_INSTALL_LIST=( "${(@s:,:)val}" )
  fi
}

# ztui_install_json_escape <string> — print the string JSON-escaped
# (without surrounding quotes).
ztui_install_json_escape() {
  emulate -L zsh
  setopt localoptions
  local s=${1:-} out='' i=1 c=''
  while (( i <= ${#s} )); do
    c=${s[$i]}
    case $c in
      '"') out+='\"' ;;
      '\') out+='\\' ;;
      $'\n') out+='\n' ;;
      $'\t') out+='\t' ;;
      $'\r') out+='\r' ;;
      *) out+="$c" ;;
    esac
    (( i++ ))
  done
  print -r -- "$out"
}

# _ztui_install_json_array <key> — print a JSON array for a comma list.
_ztui_install_json_array() {
  emulate -L zsh
  setopt localoptions
  _ztui_install_csv "$1"
  local out='[' first=1 item=''
  for item in "${ZTUI_INSTALL_LIST[@]}"; do
    item=${item## }
    item=${item%% }
    [[ -z $item ]] && continue
    (( first )) && first=0 || out+=', '
    out+="\"$(ztui_install_json_escape "$item")\""
  done
  out+=']'
  print -r -- "$out"
}

# ztui_install_manifest_json — print the full install manifest as JSON.
ztui_install_manifest_json() {
  emulate -L zsh
  setopt localoptions
  ztui_install_state_defaults
  print -r -- '{'
  print -r -- "  \"generator\": \"ztui arch installer (dry-run plan)\","
  print -r -- "  \"disk\": \"$(ztui_install_json_escape "${ZTUI_INSTALL[disk]}")\","
  print -r -- "  \"part_table\": \"$(ztui_install_json_escape "${ZTUI_INSTALL[part_table]}")\","
  print -r -- "  \"luks\": $([[ ${ZTUI_INSTALL[luks]} == yes ]] && print -r -- true || print -r -- false),"
  print -r -- "  \"root_fs\": \"$(ztui_install_json_escape "${ZTUI_INSTALL[root_fs]}")\","
  print -r -- "  \"root_size\": \"$(ztui_install_json_escape "${ZTUI_INSTALL[root_size]}")\","
  print -r -- "  \"home\": { \"mode\": \"$(ztui_install_json_escape "${ZTUI_INSTALL[home_mode]}")\", \"device\": \"$(ztui_install_json_escape "${ZTUI_INSTALL[home_device]}")\", \"size\": \"$(ztui_install_json_escape "${ZTUI_INSTALL[home_size]}")\" },"
  print -r -- "  \"swap\": { \"mode\": \"$(ztui_install_json_escape "${ZTUI_INSTALL[swap_mode]}")\", \"size\": \"$(ztui_install_json_escape "${ZTUI_INSTALL[swap_size]}")\" },"
  print -r -- "  \"zram\": { \"enabled\": $([[ ${ZTUI_INSTALL[zram]} == yes ]] && print -r -- true || print -r -- false), \"ratio\": ${ZTUI_INSTALL[zram_ratio]:-0}, \"algorithm\": \"$(ztui_install_json_escape "${ZTUI_INSTALL[zram_algo]}")\" },"
  print -r -- "  \"zswap\": $([[ ${ZTUI_INSTALL[zswap]} == yes ]] && print -r -- true || print -r -- false),"
  print -r -- "  \"btrfs_subvolumes\": $(_ztui_install_json_array btrfs_subvols),"
  print -r -- "  \"btrfs_opts\": \"$(ztui_install_json_escape "${ZTUI_INSTALL[btrfs_opts]}")\","
  print -r -- "  \"kernels\": $(_ztui_install_json_array kernels),"
  print -r -- "  \"microcode\": \"$(ztui_install_json_escape "${ZTUI_INSTALL[microcode]}")\","
  print -r -- "  \"cpu_governor\": \"$(ztui_install_json_escape "${ZTUI_INSTALL[cpu_governor]}")\","
  print -r -- "  \"gpu\": \"$(ztui_install_json_escape "${ZTUI_INSTALL[gpu]}")\","
  print -r -- "  \"gpu_driver\": \"$(ztui_install_json_escape "${ZTUI_INSTALL[gpu_driver]}")\","
  print -r -- "  \"march\": \"$(ztui_install_json_escape "${ZTUI_INSTALL[march]}")\","
  print -r -- "  \"makeflags\": \"$(ztui_install_json_escape "${ZTUI_INSTALL[makeflags]}")\","
  print -r -- "  \"lto\": $([[ ${ZTUI_INSTALL[lto]} == yes ]] && print -r -- true || print -r -- false),"
  print -r -- "  \"sccache\": $([[ ${ZTUI_INSTALL[sccache]} == yes ]] && print -r -- true || print -r -- false),"
  print -r -- "  \"ccache\": $([[ ${ZTUI_INSTALL[ccache]} == yes ]] && print -r -- true || print -r -- false),"
  print -r -- "  \"sysctl_profiles\": $(_ztui_install_json_array sysctl),"
  print -r -- "  \"aur_repos\": $(_ztui_install_json_array aur_repos),"
  print -r -- "  \"aur_helper\": \"$(ztui_install_json_escape "${ZTUI_INSTALL[aur_helper]}")\","
  print -r -- "  \"desktops\": $(_ztui_install_json_array desktops),"
  print -r -- "  \"display_manager\": \"$(ztui_install_json_escape "${ZTUI_INSTALL[dm]}")\","
  print -r -- "  \"hostname\": \"$(ztui_install_json_escape "${ZTUI_INSTALL[hostname]}")\","
  print -r -- "  \"username\": \"$(ztui_install_json_escape "${ZTUI_INSTALL[username]}")\","
  print -r -- "  \"timezone\": \"$(ztui_install_json_escape "${ZTUI_INSTALL[timezone]}")\","
  print -r -- "  \"locale\": \"$(ztui_install_json_escape "${ZTUI_INSTALL[locale]}")\""
  print -r -- '}'
}

# ztui_install_plan_text — print a human-readable summary of the plan.
ztui_install_plan_text() {
  emulate -L zsh
  setopt localoptions
  ztui_install_state_defaults
  print -r -- 'CHAD-ZUI Arch install plan (dry run — nothing has been written to disk)'
  print -r -- '======================================================================='
  print -r -- "Target disk:      ${ZTUI_INSTALL[disk]:-<not selected>}"
  print -r -- "Partition table:  ${ZTUI_INSTALL[part_table]}   LUKS2: ${ZTUI_INSTALL[luks]}"
  print -r -- "Root filesystem:  ${ZTUI_INSTALL[root_fs]} (${ZTUI_INSTALL[root_size]})"
  print -r -- "Home:             ${ZTUI_INSTALL[home_mode]}${ZTUI_INSTALL[home_device]:+ on ${ZTUI_INSTALL[home_device]}}${ZTUI_INSTALL[home_size]:+ (${ZTUI_INSTALL[home_size]})}"
  print -r -- "Swap:             ${ZTUI_INSTALL[swap_mode]} (${ZTUI_INSTALL[swap_size]})"
  print -r -- "zram:             ${ZTUI_INSTALL[zram]} (ratio ${ZTUI_INSTALL[zram_ratio]}%, ${ZTUI_INSTALL[zram_algo]})   zswap: ${ZTUI_INSTALL[zswap]}"
  print -r -- "Btrfs subvolumes: ${ZTUI_INSTALL[btrfs_subvols]}"
  print -r -- "Btrfs options:    ${ZTUI_INSTALL[btrfs_opts]}"
  print -r -- "Kernels:          ${ZTUI_INSTALL[kernels]}   microcode: ${ZTUI_INSTALL[microcode]}   governor: ${ZTUI_INSTALL[cpu_governor]}"
  print -r -- "GPU:              ${ZTUI_INSTALL[gpu]:-<auto-detect>}   driver: ${ZTUI_INSTALL[gpu_driver]:-<auto>}"
  print -r -- "Build tuning:     -march=${ZTUI_INSTALL[march]}  MAKEFLAGS=${ZTUI_INSTALL[makeflags]}  LTO=${ZTUI_INSTALL[lto]}  sccache=${ZTUI_INSTALL[sccache]}  ccache=${ZTUI_INSTALL[ccache]}"
  print -r -- "sysctl profiles:  ${ZTUI_INSTALL[sysctl]}"
  print -r -- "AUR repos:        ${ZTUI_INSTALL[aur_repos]:-<none>}   helper: ${ZTUI_INSTALL[aur_helper]}"
  print -r -- "Desktops:         ${ZTUI_INSTALL[desktops]}   display manager: ${ZTUI_INSTALL[dm]}"
  print -r -- "Hostname:         ${ZTUI_INSTALL[hostname]}   user: ${ZTUI_INSTALL[username]}   tz: ${ZTUI_INSTALL[timezone]}   locale: ${ZTUI_INSTALL[locale]}"
  print -r -- '======================================================================='
  print -r -- 'Review the generated install.sh before running it as root on the target machine.'
}

# ztui_install_script — print a deterministic bash install script.
ztui_install_script() {
  emulate -L zsh
  setopt localoptions
  ztui_install_state_defaults
  local disk=${ZTUI_INSTALL[disk]:-/dev/sda}
  local luks=${ZTUI_INSTALL[luks]}
  local root_fs=${ZTUI_INSTALL[root_fs]}
  print -r -- '#!/usr/bin/env bash'
  print -r -- '# Generated by the CHAD-ZUI Arch installer (ztui).'
  print -r -- '# REVIEW THIS SCRIPT BEFORE RUNNING IT AS ROOT. It partitions disks.'
  print -r -- '# Generated in dry-run mode; run it by hand on the target machine.'
  print -r -- 'set -euo pipefail'
  print -r -- ''
  print -r -- "DISK='${disk}'"
  print -r -- "HOSTNAME='${ZTUI_INSTALL[hostname]}'"
  print -r -- "USERNAME='${ZTUI_INSTALL[username]}'"
  print -r -- "TIMEZONE='${ZTUI_INSTALL[timezone]}'"
  print -r -- "LOCALE='${ZTUI_INSTALL[locale]}'"
  print -r -- ''
  print -r -- '# --- clock and mirrors -------------------------------------------------'
  print -r -- 'timedatectl set-ntp true'
  print -r -- 'reflector --country US --age 12 --protocol https --sort rate --save /etc/pacman.d/mirrorlist || true'
  print -r -- ''
  print -r -- '# --- partitioning -----------------------------------------------------'
  if [[ ${ZTUI_INSTALL[part_table]} == gpt ]]; then
    print -r -- 'parted "$DISK" --script mklabel gpt'
    print -r -- 'parted "$DISK" --script mkpart ESP fat32 1MiB 1025MiB'
    print -r -- 'parted "$DISK" --script set 1 esp on'
    print -r -- 'parted "$DISK" --script mkpart primary 1025MiB 100%'
  else
    print -r -- 'parted "$DISK" --script mklabel msdos'
    print -r -- 'parted "$DISK" --script mkpart primary 1MiB 1025MiB'
    print -r -- 'parted "$DISK" --script mkpart primary 1025MiB 100%'
  fi
  print -r -- ''
  if [[ $luks == yes ]]; then
    print -r -- '# --- LUKS2 encryption on the root partition ---------------------------'
    print -r -- 'cryptsetup luksFormat --type luks2 "${DISK}2"'
    print -r -- 'cryptsetup open "${DISK}2" cryptroot'
    print -r -- 'ROOTDEV=/dev/mapper/cryptroot'
  else
    print -r -- 'ROOTDEV="${DISK}2"'
  fi
  print -r -- ''
  if [[ $root_fs == btrfs ]]; then
    print -r -- '# --- btrfs root with subvolumes ----------------------------------------'
    print -r -- 'mkfs.btrfs -f "$ROOTDEV"'
    print -r -- 'mount -o compress=zstd:1,noatime,ssd,discard=async "$ROOTDEV" /mnt'
    _ztui_install_csv btrfs_subvols
    local sv=''
    for sv in "${ZTUI_INSTALL_LIST[@]}"; do
      print -r -- "btrfs subvolume create \"/mnt/$sv\""
    done
    print -r -- 'umount /mnt'
    print -r -- 'mount -o subvol=@,compress=zstd:1,noatime,ssd,discard=async "$ROOTDEV" /mnt'
    print -r -- 'mkdir -p /mnt/{boot,home,.snapshots,var/log,var/cache/pacman/pkg}'
    print -r -- 'mount -o subvol=@home,compress=zstd:1,noatime,ssd,discard=async "$ROOTDEV" /mnt/home'
    print -r -- 'mount -o subvol=@log,compress=zstd:1,noatime,ssd,discard=async "$ROOTDEV" /mnt/var/log'
    print -r -- 'mount -o subvol=@pkg,compress=zstd:1,noatime,ssd,discard=async "$ROOTDEV" /mnt/var/cache/pacman/pkg'
    print -r -- 'mount -o subvol=@snapshots,compress=zstd:1,noatime,ssd,discard=async "$ROOTDEV" /mnt/.snapshots'
  elif [[ $root_fs == ext4 ]]; then
    print -r -- '# --- ext4 root ----------------------------------------------------------'
    print -r -- 'mkfs.ext4 -F "$ROOTDEV"'
    print -r -- 'mount "$ROOTDEV" /mnt'
  else
    print -r -- '# --- xfs root -----------------------------------------------------------'
    print -r -- 'mkfs.xfs -f "$ROOTDEV"'
    print -r -- 'mount "$ROOTDEV" /mnt'
  fi
  print -r -- 'mkfs.fat -F32 "${DISK}1"'
  print -r -- 'mount --mkdir "${DISK}1" /mnt/boot'
  print -r -- ''
  case ${ZTUI_INSTALL[swap_mode]} in
    partition)
      print -r -- '# --- dedicated swap partition is expected on the disk already --------'
      print -r -- "mkswap \"\${DISK}3\" && swapon \"\${DISK}3\""
      ;;
    file)
      print -r -- '# --- swapfile ----------------------------------------------------------'
      print -r -- "fallocate -l ${ZTUI_INSTALL[swap_size]} /mnt/swapfile && chmod 600 /mnt/swapfile"
      print -r -- 'mkswap /mnt/swapfile && swapon /mnt/swapfile'
      ;;
    subvolume)
      print -r -- '# --- @swap btrfs subvolume (nocow) -------------------------------------'
      print -r -- 'btrfs subvolume create /mnt/swap'
      print -r -- 'chattr +C /mnt/swap'
      print -r -- "fallocate -l ${ZTUI_INSTALL[swap_size]} /mnt/swap/swapfile && chmod 600 /mnt/swap/swapfile"
      print -r -- 'mkswap /mnt/swap/swapfile && swapon /mnt/swap/swapfile'
      ;;
  esac
  if [[ ${ZTUI_INSTALL[zram]} == yes ]]; then
    print -r -- ''
    print -r -- '# --- zram (configured in the installed system, see below) --------------'
    print -r -- "echo 'zram ${ZTUI_INSTALL[zram_ratio]}% ${ZTUI_INSTALL[zram_algo]}' > /mnt/etc/zram-generator.conf"
  fi
  print -r -- ''
  print -r -- '# --- base install ------------------------------------------------------'
  _ztui_install_csv kernels
  local kernels_line=''
  kernels_line="${(j: :)ZTUI_INSTALL_LIST}"
  # Only a real microcode package goes on the pacstrap line; "auto" and
  # "none" mean "decide at install time" / "skip it", not a package.
  local ucode_pkg=''
  case ${ZTUI_INSTALL[microcode]:-} in
    intel-ucode|amd-ucode) ucode_pkg=${ZTUI_INSTALL[microcode]} ;;
  esac
  print -r -- "pacstrap -K /mnt base base-devel linux-firmware ${kernels_line} ${ucode_pkg}"
  print -r -- 'genfstab -U /mnt >> /mnt/etc/fstab'
  print -r -- ''
  print -r -- '# --- in-chroot configuration -------------------------------------------'
  print -r -- 'arch-chroot /mnt /bin/bash <<CHROOT_EOF'
  print -r -- 'set -euo pipefail'
  print -r -- 'ln -sf "/usr/share/zoneinfo/$TIMEZONE" /etc/localtime'
  print -r -- 'hwclock --systohc'
  print -r -- "sed -i \"s/^#\\(\$LOCALE\\)/\\1/\" /etc/locale.gen && locale-gen"
  print -r -- "echo \"LANG=\$LOCALE\" > /etc/locale.conf"
  print -r -- "echo \"\$HOSTNAME\" > /etc/hostname"
  print -r -- "useradd -m -G wheel -s /bin/zsh \"\$USERNAME\" || useradd -m -G wheel \"\$USERNAME\""
  print -r -- "sed -i 's/^# %wheel ALL=(ALL:ALL) ALL/%wheel ALL=(ALL:ALL) ALL/' /etc/sudoers"
  _ztui_install_csv sysctl
  local prof=''
  for prof in "${ZTUI_INSTALL_LIST[@]}"; do
    case $prof in
      vm-swappiness-10) print -r -- "printf 'vm.swappiness=10\\n' > /etc/sysctl.d/99-swappiness.conf" ;;
      bbr) print -r -- "printf 'net.core.default_qdisc=fq\\nnet.ipv4.tcp_congestion_control=bbr\\n' > /etc/sysctl.d/99-bbr.conf" ;;
      gaming) print -r -- "printf 'vm.max_map_count=16777216\\nfs.inotify.max_user_watches=524288\\n' > /etc/sysctl.d/99-gaming.conf" ;;
      low-latency) print -r -- "printf 'vm.dirty_ratio=10\\nvm.dirty_background_ratio=5\\n' > /etc/sysctl.d/99-low-latency.conf" ;;
    esac
  done
  print -r -- "sed -i \"s/^CFLAGS=.*/CFLAGS='-march=${ZTUI_INSTALL[march]} -O2 -pipe -fno-plt -fexceptions -Wp,-D_FORTIFY_SOURCE=3 -Wformat -Werror=format-security -fstack-clash-protection -fcf-protection'/\" /etc/makepkg.conf"
  print -r -- "sed -i \"s/^MAKEFLAGS=.*/MAKEFLAGS='${ZTUI_INSTALL[makeflags]}'/\" /etc/makepkg.conf"
  if [[ ${ZTUI_INSTALL[lto]} == yes ]]; then
    print -r -- "sed -i \"s/^#\\?OPTIONS=.*/OPTIONS=(strip docs !libtool !staticlibs emptydirs zipman purge !debug lto)/\" /etc/makepkg.conf"
  fi
  if [[ ${ZTUI_INSTALL[ccache]} == yes ]]; then
    print -r -- "pacman -S --noconfirm ccache"
    print -r -- "sed -i \"s/^BUILDENV=.*/BUILDENV=(!distcc color ccache check !sign)/\" /etc/makepkg.conf"
  fi
  if [[ ${ZTUI_INSTALL[sccache]} == yes ]]; then
    print -r -- "pacman -S --noconfirm sccache"
  fi
  if [[ ${ZTUI_INSTALL[zram]} == yes ]]; then
    print -r -- "pacman -S --noconfirm zram-generator"
    print -r -- "printf '[zram0]\\nzram-size = ${ZTUI_INSTALL[zram_ratio]}%\\ncompression-algorithm = ${ZTUI_INSTALL[zram_algo]}\\n' > /etc/systemd/zram-generator.conf"
  fi
  _ztui_install_csv aur_repos
  local repo=''
  for repo in "${ZTUI_INSTALL_LIST[@]}"; do
    case $repo in
      Chaotic-AUR)
        print -r -- "pacman-key --recv-key 3056516464EFD7B7D --keyserver keyserver.ubuntu.com && pacman-key --lsign-key 3056516464EFD7B7D"
        print -r -- "printf '\\n[chaotic-aur]\\nInclude = /etc/pacman.d/chaotic-mirrorlist\\n' >> /etc/pacman.conf"
        ;;
      CachyOS)
        print -r -- "printf '\\n[cachyos]\\nInclude = /etc/pacman.d/cachyos-mirrorlist\\n' >> /etc/pacman.conf"
        ;;
      EndeavourOS)
        print -r -- "printf '\\n[endeavouros]\\nInclude = /etc/pacman.d/endeavouros-mirrorlist\\n' >> /etc/pacman.conf"
        ;;
    esac
  done
  print -r -- 'pacman -Sy'
  _ztui_install_csv desktops
  local de=''
  for de in "${ZTUI_INSTALL_LIST[@]}"; do
    case $de in
      'KDE Plasma') print -r -- 'pacman -S --noconfirm plasma-meta kde-applications-meta' ;;
      GNOME) print -r -- 'pacman -S --noconfirm gnome gnome-extra' ;;
      Hyprland) print -r -- 'pacman -S --noconfirm hyprland xdg-desktop-portal-hyprland' ;;
      Sway) print -r -- 'pacman -S --noconfirm sway swaybg foot' ;;
      Cosmic) print -r -- 'pacman -S --noconfirm cosmic' ;;
      XFCE) print -r -- 'pacman -S --noconfirm xfce4 xfce4-goodies' ;;
      i3) print -r -- 'pacman -S --noconfirm i3-wm i3status dmenu' ;;
    esac
  done
  case ${ZTUI_INSTALL[dm]} in
    sddm) print -r -- 'pacman -S --noconfirm sddm && systemctl enable sddm' ;;
    gdm) print -r -- 'pacman -S --noconfirm gdm && systemctl enable gdm' ;;
    ly) print -r -- 'pacman -S --noconfirm ly && systemctl enable ly' ;;
  esac
  print -r -- 'CHROOT_EOF'
  print -r -- ''
  print -r -- '# --- bootloader --------------------------------------------------------'
  print -r -- 'arch-chroot /mnt bootctl install'
  print -r -- 'echo "Installation plan complete. Review, set passwords, then reboot."'
}

# ztui_install_generate <dir> — write install.sh, manifest.json, plan.txt.
ztui_install_generate() {
  emulate -L zsh
  setopt localoptions
  local dir=${1:-}
  if [[ -z $dir ]]; then
    print -u2 -- "ztui: ztui_install_generate needs an output directory"
    return 1
  fi
  zmodload zsh/files 2>/dev/null
  if [[ ! -d $dir ]]; then
    mkdir -p "$dir" 2>/dev/null || { print -u2 -- "ztui: cannot create directory '$dir'"; return 1; }
  fi
  ztui_install_script > "$dir/install.sh"
  ztui_install_manifest_json > "$dir/manifest.json"
  ztui_install_plan_text > "$dir/plan.txt"
  print -r -- "$dir/install.sh"
  print -r -- "$dir/manifest.json"
  print -r -- "$dir/plan.txt"
  return 0
}
