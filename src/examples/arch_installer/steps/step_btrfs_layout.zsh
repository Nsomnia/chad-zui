# src/examples/arch_installer/steps/step_btrfs_layout.zsh — Interactive Btrfs subvolume tree editor (pure Zsh)
emulate -L zsh
setopt localoptions

if ! (( $+functions[_ztui_install_choose] )); then
  _ztui_step_here=${(%):-%x}
  _ztui_step_dir=${_ztui_step_here:h}
  [[ -r $_ztui_step_dir/../installer_main.zsh ]] && source "$_ztui_step_dir/../installer_main.zsh"
  unset _ztui_step_here _ztui_step_dir
fi

# Default layout (also the config_generator default).
typeset -g -a ZTUI_BTRFS_DEFAULT_SUBVOLS=(
  @ @home @log @pkg @snapshots
)

# _ztui_btrfs_tree_items — print the current subvolume list, one per line.
_ztui_btrfs_tree_items() {
  emulate -L zsh
  setopt localoptions
  local sv=''
  _ztui_install_csv btrfs_subvols
  for sv in "${ZTUI_INSTALL_LIST[@]}"; do
    print -r -- "$sv"
  done
}

# ztui_install_step_btrfs_layout — returns 0 (continue), 1 (cancel), 2 (back).
# When the TreeViewWidget + event loop are available the subvolume tree
# is edited in the tree widget; otherwise a text menu (add / remove /
# rename / move up / move down / done) drives the same list. Per-subvolume
# mount options are edited as one comma list (btrfs_opts) for the whole
# filesystem; the default is compress=zstd:1,noatime,ssd,discard=async.
ztui_install_step_btrfs_layout() {
  emulate -L zsh
  setopt localoptions
  if [[ ${ZTUI_INSTALL[root_fs]:-} != btrfs ]]; then
    _ztui_install_info 'Btrfs layout' 'Root filesystem is not btrfs, so there is no subvolume layout to edit.'
    return 0
  fi
  if (( $+functions[zobj_new] && $+functions[ztui_event_loop] )); then
    # TreeViewWidget reads `nodes` ("depth|expanded|label" lines) at
    # construction time; Enter confirms the edited tree, ESC cancels.
    # (No « Back in widget mode: ESC aborts the wizard step.)
    _ztui_install_csv btrfs_subvols
    local -a nodes=()
    local sv=''
    for sv in "${ZTUI_INSTALL_LIST[@]}"; do nodes+=( "0|1|$sv" ); done
    local id='btrfs_tree'
    zobj_new TreeViewWidget "$id" "title=Btrfs subvolumes (Enter to confirm, ESC to cancel)" "nodes=${(F)nodes}" || return 1
    ztui_event_loop "$id"
    local rc=$?
    if [[ $ZTUI_RESULT == select:* ]]; then
      # Read the edited tree back from the `nodes` prop.
      local back=''
      back=$(zobj_get "$id" nodes 2>/dev/null) || back=''
      local -a edited=()
      local line=''
      while IFS= read -r line; do
        [[ $line == *'|'* ]] || continue
        edited+=( "${line##*|}" )
      done <<< "$back"
      ZTUI_INSTALL[btrfs_subvols]="${(j:,:)edited}"
    fi
    zobj_destroy "$id" 2>/dev/null || true
    case $ZTUI_RESULT in
      select:*) return 0 ;;
      *) return 1 ;;
    esac
  fi
  while true; do
    _ztui_install_csv btrfs_subvols
    local -a menu=()
    menu=( 'Done — keep this layout' 'Add a subvolume' 'Remove a subvolume' 'Rename a subvolume' 'Move a subvolume up' 'Move a subvolume down' 'Edit mount options' '« Back' )
    local current=''
    current="${(j:, :)ZTUI_INSTALL_LIST}"
    if ! _ztui_install_choose 'Btrfs subvolumes' "Current layout: $current" "${menu[@]}"; then
      return 1
    fi
    case ${ZTUI_INSTALL_CHOICE:-} in
      'Done — keep this layout') return 0 ;;
      '« Back') return 2 ;;
      'Add a subvolume')
        if ! _ztui_install_input 'Add subvolume' 'New subvolume name (e.g. @srv, @var/tmp)' ''; then
          return 1
        fi
        local name=${ZTUI_INSTALL_INPUT:-}
        [[ -z $name ]] && continue
        _ztui_install_csv btrfs_subvols
        ZTUI_INSTALL_LIST+=( "$name" )
        ZTUI_INSTALL[btrfs_subvols]="${(j:,:)ZTUI_INSTALL_LIST}"
        ;;
      'Remove a subvolume')
        _ztui_install_csv btrfs_subvols
        if ! _ztui_install_choose 'Remove subvolume' 'Which subvolume should go?' "${ZTUI_INSTALL_LIST[@]}"; then
          return 1
        fi
        local gone=${ZTUI_INSTALL_CHOICE:-}
        local -a kept=()
        kept=()
        local sv=''
        for sv in "${ZTUI_INSTALL_LIST[@]}"; do
          [[ $sv != $gone ]] && kept+=( "$sv" )
        done
        ZTUI_INSTALL[btrfs_subvols]="${(j:,:)kept}"
        ;;
      'Rename a subvolume')
        _ztui_install_csv btrfs_subvols
        if ! _ztui_install_choose 'Rename subvolume' 'Which subvolume?' "${ZTUI_INSTALL_LIST[@]}"; then
          return 1
        fi
        local old=${ZTUI_INSTALL_CHOICE:-}
        if ! _ztui_install_input 'Rename subvolume' "New name for '$old'" "$old"; then
          return 1
        fi
        local new=${ZTUI_INSTALL_INPUT:-$old}
        local -a renamed=()
        renamed=()
        local sv=''
        for sv in "${ZTUI_INSTALL_LIST[@]}"; do
          [[ $sv == $old ]] && renamed+=( "$new" ) || renamed+=( "$sv" )
        done
        ZTUI_INSTALL[btrfs_subvols]="${(j:,:)renamed}"
        ;;
      'Move a subvolume up'|'Move a subvolume down')
        local dir=up
        [[ ${ZTUI_INSTALL_CHOICE:-} == 'Move a subvolume down' ]] && dir=down
        _ztui_install_csv btrfs_subvols
        if ! _ztui_install_choose "Move $dir" 'Which subvolume?' "${ZTUI_INSTALL_LIST[@]}"; then
          return 1
        fi
        local target=${ZTUI_INSTALL_CHOICE:-}
        local -i idx=0 n=${#ZTUI_INSTALL_LIST}
        local -i i=0
        for (( i = 1; i <= n; i++ )); do
          [[ ${ZTUI_INSTALL_LIST[$i]} == $target ]] && idx=$i
        done
        if [[ $dir == up ]] && (( idx > 1 )); then
          local tmp=${ZTUI_INSTALL_LIST[$(( idx - 1 ))]}
          ZTUI_INSTALL_LIST[$(( idx - 1 ))]=${ZTUI_INSTALL_LIST[$idx]}
          ZTUI_INSTALL_LIST[$idx]=$tmp
        elif [[ $dir == down ]] && (( idx < n )); then
          local tmp=${ZTUI_INSTALL_LIST[$(( idx + 1 ))]}
          ZTUI_INSTALL_LIST[$(( idx + 1 ))]=${ZTUI_INSTALL_LIST[$idx]}
          ZTUI_INSTALL_LIST[$idx]=$tmp
        fi
        ZTUI_INSTALL[btrfs_subvols]="${(j:,:)ZTUI_INSTALL_LIST}"
        ;;
      'Edit mount options')
        if ! _ztui_install_input 'Mount options' 'Mount options for all subvolumes (comma-separated)' "${ZTUI_INSTALL[btrfs_opts]}"; then
          return 1
        fi
        ZTUI_INSTALL[btrfs_opts]=${ZTUI_INSTALL_INPUT:-}
        ;;
    esac
  done
}
