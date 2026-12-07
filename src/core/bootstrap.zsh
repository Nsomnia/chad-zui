# src/core/bootstrap.zsh — Module loader (zmodload), Zsh option setup, trap handlers
emulate -L zsh
# Option setup must land in the caller's (process) scope, not this file's
# source scope: temporarily drop localoptions, set the process options,
# then restore it. Without this dance the options would be reverted when
# sourcing returns (verified against zsh 5.9).
unsetopt localoptions
setopt extended_glob no_beep no_flow_control
setopt localoptions

# Guard against double-sourcing.
if (( ${+ZTUI_BOOTSTRAP_LOADED} )); then
  return 0
fi
typeset -g ZTUI_BOOTSTRAP_LOADED=1

typeset -g ZTUI_VERSION=0.1.0
typeset -g ZTUI_BOOTSTRAP_OK=1

# Repository root. bin/ztui sets ZTUI_ROOT before sourcing; fall back to
# this file's own location (three levels up: src/core/bootstrap.zsh).
if [[ -z ${ZTUI_ROOT:-} ]]; then
  ZTUI_ROOT=${${(%):-%x}:A:h:h:h}
fi

# --- Module loading -------------------------------------------------------
# Required modules: the runtime cannot work without these.
typeset -ga ZTUI_REQUIRED_MODULES=(
  zsh/curses zsh/terminfo zsh/zutil zsh/parameter zsh/zselect
  zsh/system zsh/datetime zsh/stat zsh/files zsh/pcre zsh/mapfile zsh/mathfunc
)
# Optional modules: loaded when present, silently skipped when absent.
typeset -ga ZTUI_OPTIONAL_MODULES=(
  zsh/zpty zsh/termcap zsh/zle zsh/cap zsh/clone zsh/db/gdbm
)
typeset -ga ZTUI_MISSING_MODULES=()

_ztui_bootstrap_load_modules() {
  emulate -L zsh
  setopt localoptions
  local mod
  for mod in $ZTUI_REQUIRED_MODULES; do
    if ! zmodload "$mod" 2>/dev/null; then
      print -u2 "ztui: required module [$mod] could not be loaded"
      ZTUI_MISSING_MODULES+=("$mod")
      ZTUI_BOOTSTRAP_OK=0
    fi
  done
  for mod in $ZTUI_OPTIONAL_MODULES; do
    zmodload "$mod" 2>/dev/null
  done
}

# --- Library loading ------------------------------------------------------
# Every library file, in dependency order. Files that do not exist yet
# (other agents' work still in progress) are skipped and recorded in
# ZTUI_BOOTSTRAP_MISSING instead of aborting the whole framework: the
# core and CLI must stay usable while the scaffold is being built in
# parallel. Anything that needs a missing file reports it at call time.
typeset -ga ZTUI_BOOTSTRAP_FILES=(
  src/core/class_system.zsh
  src/core/error_handler.zsh
  src/core/tty_io.zsh
  src/core/event_loop.zsh
  src/cli/pipe_ingestor.zsh
  src/cli/help_renderer.zsh
  src/cli/router.zsh
  src/ui/layout/viewport_manager.zsh
  src/ui/layout/box_model.zsh
  src/ui/layout/scrollable_region.zsh
  src/ui/input/key_decoder.zsh
  src/ui/input/text_buffer.zsh
  src/ui/theme/capability_detector.zsh
  src/ui/theme/theme_engine.zsh
  src/ui/theme/presets/dialog_classic.zsh
  src/ui/theme/presets/tty_monochrome.zsh
  src/ui/theme/presets/modern_dark.zsh
  src/ui/widgets/base_widget.zsh
  src/ui/widgets/button_bar.zsh
  src/ui/widgets/msgbox_widget.zsh
  src/ui/widgets/confirm_widget.zsh
  src/ui/widgets/inputbox_widget.zsh
  src/ui/widgets/multiselect_widget.zsh
  src/ui/widgets/singleselect_widget.zsh
  src/ui/widgets/numselect_widget.zsh
  src/ui/widgets/gauge_widget.zsh
  src/ui/widgets/spinner_widget.zsh
  src/ui/widgets/treeview_widget.zsh
  src/ui/widgets/form_widget.zsh
  src/dsl/lexer.zsh
  src/dsl/parser.zsh
  src/dsl/linter.zsh
  src/dsl/runtime.zsh
  src/plugins/plugin_manager.zsh
  src/plugins/hook_registry.zsh
  src/plugins/plugin_api.zsh
  src/examples/arch_installer/installer_main.zsh
  src/examples/arch_installer/config_generator.zsh
  src/examples/arch_installer/steps/step_disk_select.zsh
  src/examples/arch_installer/steps/step_partitions.zsh
  src/examples/arch_installer/steps/step_btrfs_layout.zsh
  src/examples/arch_installer/steps/step_kernel_cpu.zsh
  src/examples/arch_installer/steps/step_gpu_drivers.zsh
  src/examples/arch_installer/steps/step_performance.zsh
  src/examples/arch_installer/steps/step_aur_repos.zsh
  src/examples/arch_installer/steps/step_desktops.zsh
  src/examples/arch_installer/steps/step_summary.zsh
)
typeset -ga ZTUI_BOOTSTRAP_MISSING=()

_ztui_bootstrap_load_libraries() {
  emulate -L zsh
  setopt localoptions
  local f
  for f in $ZTUI_BOOTSTRAP_FILES; do
    if [[ -f $ZTUI_ROOT/$f ]]; then
      source "$ZTUI_ROOT/$f"
    else
      ZTUI_BOOTSTRAP_MISSING+=("$f")
    fi
  done
}

_ztui_bootstrap_load_modules
_ztui_bootstrap_load_libraries

# Arm the SIGINT/SIGWINCH handlers HERE, at top level — not inside a
# function. With localoptions in effect (every library file runs under
# `emulate -L zsh`), a `trap` set inside a function reverts when that
# function returns (verified), and a TRAPxxx function defined while a
# loader function is running is local to that loader and vanishes on
# return (verified: ${+functions[TRAPINT]} was 0 inside the event loop).
# A `trap` builtin call at top level of a sourced file persists.
# See src/core/event_loop.zsh for the handler bodies.
if (( ${+functions[ztui_trap_int]} )); then
  trap 'ztui_trap_int' INT
fi
if (( ${+functions[ztui_trap_winch]} )); then
  trap 'ztui_trap_winch' WINCH
fi

# Opt-in error trap: set ZTUI_ERROR_TRAP=1 before sourcing bootstrap.
# Installed here at top level for the same scoping reason as above.
if [[ -n ${ZTUI_ERROR_TRAP:-} ]] && (( ${+functions[ztui_error_trap_handler]} )); then
  trap 'ztui_error_trap_handler' ERR
fi
