# CHAD-TUI

**The Superior Terminal User Interface Framework**

[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](https://opensource.org/licenses/MIT)

"I use Arch btw" - Every DevOps Team Lead Ever

Written in pure zsh because bash is for junior devs who still use Ubuntu.

## Project Prompt And Grand Overview

As follows is a general rough outline of the project

---

# **ZUI** — A Zsh-Native TUI Framework (think `zdialog` combined with `zgum` i.e. the visuals of `dialog` fused with the command line configurability of `gum` and as a bonus the performance of `whiptail`

> **AUTONOMOUS DEVELOPMENT DIRECTIVE (LLM SYSTEM PROMPT & ARCHITECTURAL BLUEPRINT):**
> This `README.md` serves as the complete architectural specification, engineering contract, and autonomous implementation blueprint for this repository. You have full autonomy to design, scaffold, implement, refactor, and test the entire codebase.
>
> **Core Engineering Mandates:**
> 1. **Pure Zsh Core:** The core runtime, UI rendering engine, CLI parser, input handler, layout manager, theming engine, and plugin loader MUST be written in **100% pure Zsh** (`#!/usr/bin/env zsh`), requiring zero external compiled binaries (`dialog`, `whiptail`, `gum`, `fzf`, `jq`, `python`, etc.) so it runs out-of-the-box on any POSIX/UNIX system with Zsh installed.
> 2. **Zsh Built-in Modules First:** Maximize usage of Zsh’s native loadable modules (`zmodload`)—specifically `zsh/curses` (`zcurses`) for TUI rendering—alongside custom Zsh modules or object-oriented library abstractions to keep the codebase modular, fast, and clean.
> 3. **Single Responsibility & Granular Directory Structure (SRP / SIP):** Organize the codebase into deeply nested, self-describing subdirectories and files. Every file and directory name MUST explicitly describe its exact responsibility. Keep individual files concise, cohesive, and single-purpose to maximize token efficiency during iterative development and refactoring.
> 4. **Zsh Object-Oriented “Class” Architecture:** Implement reusable Zsh library “classes” (using associative arrays, namespaced functions, constructor/destructor patterns, and dynamic dispatch) for UI widgets, layout containers, event loops, themes, and plugins.
> 5. **Debugging & Verification:** Check for and utilize `zshdb` (if available in the environment) alongside automated Zsh test harnesses (`zpty` pseudo-terminal testing) to verify interactive keystrokes, terminal resizing (`SIGWINCH`), and rendering bounds.

—

## 1. Project Overview & Vision

This project is a **Zsh-native Terminal User Interface (TUI) framework and CLI utility** combining the visual polish, widget richness, and classic aesthetics of **`dialog` / `whiptail`** with the ergonomic, composable, pipe-friendly CLI ergonomics of **`gum`**.

End users and script authors can invoke interactive TUI components directly from shell pipelines (e.g., `lsblk -J | ztui multiselect ...`) or define complex multi-screen wizards via **CLI flags**, a **declarative custom TUI markup/scripting language (`.ztui`)**, or **third-party plugins**.

### Key Capabilities
* **Visual Parity with `dialog`:** Classic shadowed/bordered windows, titles, subtitles, scrollable viewports, button bars (`< OK >`, `< Cancel >`, `< Yes >`, `< No >`), gauges/progress bars, checklists, radio lists, input boxes, and file/tree browsers.
* **CLI Ergonomics Modelled on `gum`:** Clean subcommands (`ztui confirm`, `ztui choose`, `ztui input`, `ztui spin`, `ztui pager`, etc.) with intuitive flags, stdin piping, and clean stdout value emission (rendering TUI to `/dev/tty` while reserving `stdout` strictly for user selections).
* **Continuous Dynamic Sizing (`SIGWINCH`):** Every window, widget, border, and text input field dynamically recalculates its geometry in real time whenever the terminal is resized.
* **Adaptive Theming Engine:** Automatically detects terminal color capabilities (`$terminfo[colors]`, `$COLORTERM`, `$TERM`) at startup and seamlessly degrades between **24-bit TrueColor**, **256-color**, **16-color ANSI**, and **monochrome TTY-safe** palettes.
* **Extensible Plugin & Custom DSL Ecosystem:** Supports third-party plugins and a custom declarative TUI markup/scripting language complete with a pure-Zsh lexer, parser, and linter.

—

## 2. Zsh Built-in Modules (`zmodload`) Architecture

The framework MUST leverage Zsh’s native C-backed loadable modules via `zmodload` rather than spawning external subshells (`awk`, `sed`, `grep`, `tput`, `cut`, `tr`, `date`, `sleep`).

### Primary UI & Terminal Modules
| Zsh Module | Purpose & Architectural Role in This Project |
| :— | :— |
| **`zsh/curses`** | **Mandatory primary TUI engine (`zcurses`).** Manages windows (`addwin`, `delwin`), borders, colors/attributes (`attr`, `bg`), cursor visibility, non-blocking/timed keystroke reading (`input`), scrolling regions, and screen refreshing (`refresh`) without flicker. |
| **`zsh/terminfo`** | Queries terminal capabilities (`$terminfo[colors]`, `$terminfo[cols]`, `$terminfo[lines]`, `$terminfo[cup]`) to drive the adaptive TTY-safe vs. full-color theming engine. |
| **`zsh/termcap`** | Fallback terminal capability querying for legacy or minimal TTY environments where `terminfo` entries are incomplete. |
| **`zsh/zle`** | Used for fallback line-editing widgets or custom keymap bindings when operating in non-curses inline/fallback modes. |
| **`zsh/zpty`** | Spawns pseudo-terminals for automated headless integration testing of interactive `zcurses` widgets, keystroke simulation, and `SIGWINCH` resize testing. |

### Core Data, I/O, System & Utility Modules
| Zsh Module | Purpose & Architectural Role in This Project |
| :— | :— |
| **`zsh/zutil`** | Powers `zparseopts` for high-speed, standardized CLI flag parsing across all subcommands and modes, plus `zstyle` for hierarchical configuration, theming overrides, and plugin settings. |
| **`zsh/parameter`** | Introspects Zsh internals (`$functions`, `$parameters`, `$commands`, `$modules`, `$funcstack`, `$widgets`) to implement Zsh “class” inheritance/dispatch, plugin hook discovery, and stack-trace debugging. |
| **`zsh/zselect`** | Multiplexes file descriptors with sub-second timeouts—critical for reading piped `stdin` streams asynchronously while simultaneously polling `/dev/tty` for user input. |
| **`zsh/system`** | Provides `sysread`, `syswrite`, `syserror`, `sysopen`, and `$sysparams[pid]` for zero-fork, non-blocking I/O on `/dev/tty` and FIFOs/pipes. |
| **`zsh/datetime`** | Provides `$EPOCHSECONDS`, `$EPOCHREALTIME`, and `strftime` for animation frame timing, spinner ticks, input debouncing, and benchmark logging without `date` forks. |
| **`zsh/stat`** | Built-in `zstat` for inspecting file sizes, permissions, timestamps, and block device metadata in file pickers and disk partitioners without `stat` or `ls` subshells. |
| **`zsh/files`** | Built-in `mkdir`, `rm`, `mv`, `ln`, `chmod`, `chown` for safe file/plugin cache management and Arch installer operations without external forks. |
| **`zsh/pcre` / `zsh/regex`** | Native compiled regular expression matching (`=~` with `pcre` or `regex`) for the custom DSL lexer/linter, input validation masks, and pipe output filtering. |
| **`zsh/mapfile`** | Memory-mapped file I/O (`$mapfile[path]`) for fast reading/writing of configuration files, themes, `.ztui` layouts, and system configs (`/etc/sysctl.d/`, `makepkg.conf`). |
| **`zsh/mathfunc`** | Floating-point math functions (`sin`, `cos`, `ceil`, `floor`, `min`, `max`) for proportional layout geometry calculations, gauge percentages, and smooth easing animations. |
| **`zsh/cap` / `zsh/clone`** | Process/terminal cloning and POSIX capability inspection when running privileged installer routines. |
| **`zsh/db/gdbm`** *(optional)* | Persistent key-value caching for compiled `.ztui` ASTs, plugin registries, or installer state snapshots when available on the host. |

> **Custom Zsh Modules Note:** Keep the core 100% pure Zsh. If optional C-based custom Zsh modules are ever added in `modules/native/`, they must be strictly optional accelerators with pure-Zsh fallbacks.

—

## 3. Directory & File Architecture (Single Responsibility Principle)

Follow strict **Single Responsibility Principle (SRP)** and clean separation of concerns. Every file and folder name must describe its exact contents.

```text
.
├── bin/
│   └── ztui                                # Main executable entrypoint (#!/usr/bin/env zsh)
├── src/
│   ├── core/
│   │   ├── bootstrap.zsh                   # Module loader (zmodload), Zsh option setup, trap handlers
│   │   ├── class_system.zsh                # Pure-Zsh OOP “class” engine (new, destroy, method dispatch, state)
│   │   ├── event_loop.zsh                  # Main zcurses event loop, SIGWINCH handler, input router
│   │   ├── tty_io.zsh                      # /dev/tty isolation vs stdin/stdout pipe management
│   │   └── error_handler.zsh               # Stack traces ($funcstack), clean zcurses teardown on crash/SIGINT
│   ├── cli/
│   │   ├── router.zsh                      # Subcommand dispatcher & global flag parser (zparseopts)
│   │   ├── help_renderer.zsh               # Richly colored, styled usage & help output generator per mode
│   │   └── pipe_ingestor.zsh               # Stdin line/delimiter/column parser (e.g., lsblk, ps, find)
│   ├── ui/
│   │   ├── layout/
│   │   │   ├── viewport_manager.zsh        # Dynamic terminal dimension tracking ($COLUMNS x $LINES)
│   │   │   ├── box_model.zsh               # Padding, margins, borders, shadows, centering math
│   │   │   └── scrollable_region.zsh       # Vertical & horizontal scroll offset & scrollbar calculations
│   │   ├── input/
│   │   │   ├── key_decoder.zsh             # Normalizes zcurses keycodes, escape sequences, Vi/Emacs keys
│   │   │   └── text_buffer.zsh             # Single/multi-line text buffer: cursor, backspace, delete, horizontal scroll
│   │   ├── theme/
│   │   │   ├── capability_detector.zsh     # Detects TrueColor / 256 / 16 / TTY-monochrome support
│   │   │   ├── theme_engine.zsh            # Applies zcurses color pairs & attributes (bold, reverse, dim)
│   │   │   └── presets/
│   │   │       ├── dialog_classic.zsh      # Authentic blue/gray/cyan `dialog` look & feel
│   │   │       ├── tty_monochrome.zsh      # High-contrast TTY-safe ASCII/box-drawing fallback theme
│   │   │       └── modern_dark.zsh         # Modern gum-inspired dark palette
│   │   └── widgets/
│   │       ├── base_widget.zsh             # Abstract base class for all TUI widgets
│   │       ├── button_bar.zsh              # Focusable < OK > / < Cancel > / < Yes > / < No > bar
│   │       ├── msgbox_widget.zsh           # Information printout & scrollable text viewer
│   │       ├── confirm_widget.zsh          # Boolean select / Yes-No dialog with optional Cancel & default focus
│   │       ├── inputbox_widget.zsh         # Dynamic-width text input with horizontal scrolling & password masking
│   │       ├── multiselect_widget.zsh      # Checkbox list with min/max selection constraints & search filter
│   │       ├── singleselect_widget.zsh     # Radio list / menu selection
│   │       ├── numselect_widget.zsh        # Numerical spinbox with +/- / Up/Down / PageUp/PageDown step increments
│   │       ├── gauge_widget.zsh            # Real-time progress bar driven by stdin percentage updates
│   │       ├── spinner_widget.zsh          # Animated progress indicator wrapping long-running commands
│   │       ├── treeview_widget.zsh         # Hierarchical expandable tree (used for Btrfs subvolumes & files)
│   │       └── form_widget.zsh             # Multi-field form combining inputs, toggles, and selectors
│   ├── dsl/
│   │   ├── lexer.zsh                       # Tokenizer for custom .ztui declarative markup/script format
│   │   ├── parser.zsh                      # Builds widget & screen AST from .ztui files
│   │   ├── linter.zsh                      # Static validator & syntax/semantic error reporter for .ztui files
│   │   └── runtime.zsh                     # Executes parsed .ztui definitions and binds callbacks/variables
│   ├── plugins/
│   │   ├── plugin_manager.zsh              # Discovers, validates, loads, and sandboxes third-party plugins
│   │   ├── hook_registry.zsh               # Lifecycle & keybinding hooks (pre_render, post_input, on_select)
│   │   └── plugin_api.zsh                  # Public Zsh class/function SDK exposed to plugin authors
│   └── examples/
│       └── arch_installer/                 # Flagship reference app: Calamares-inspired Arch Linux Installer
│           ├── installer_main.zsh          # Wizard orchestrator & state machine
│           ├── config_generator.zsh        # Emits reproducible install plan / shell script / JSON
│           └── steps/
│               ├── step_disk_select.zsh    # Block device selection via lsblk pipe ingestion
│               ├── step_partitions.zsh     # Root, separate /home (partition/device/subvolume), Swap (subvol/file/part), zram/zswap
│               ├── step_btrfs_layout.zsh   # Interactive Btrfs subvolume tree editor (add/remove/modify/nest/reorder)
│               ├── step_kernel_cpu.zsh     # Kernel selection, CPU microcode & architecture-specific flags
│               ├── step_gpu_drivers.zsh    # GPU detection & driver stack configuration
│               ├── step_performance.zsh    # sccache/ccache, makepkg.conf (MAKEFLAGS, LTO, march), sysctl & kernel tweaks
│               ├── step_aur_repos.zsh      # Unofficial Arch User Repositories (Chaotic-AUR, CachyOS, etc.) & AUR helpers
│               ├── step_desktops.zsh       # Multi-select Desktop Environments / Window Managers
│               └── step_summary.zsh        # Final review & confirmation screen
├── docs/
│   ├── DSL_SPECIFICATION.md                # Grammar and syntax guide for .ztui declarative markup
│   └── PLUGIN_DEVELOPMENT.md               # Guide for building third-party Zsh plugins
└── tests/
    ├── run_tests.zsh                       # Master test runner
    ├── unit/                               # Unit tests for class system, text buffer, CLI parser, DSL linter
    └── integration/                        # zpty-driven interactive TUI & SIGWINCH resize tests
```

—

## 4. Core Technical Specifications

### 4.1 Zsh Object-Oriented “Class” Paradigm (`src/core/class_system.zsh`)
To keep the codebase modular, extensible, and token-efficient, all UI components, layouts, and plugins are implemented as Zsh “classes”:
* **Instance State:** Stored in uniquely keyed global associative arrays (e.g., `__ZOBJ_<CLASS>_<ID>_PROPS`) to avoid subshell variable-loss issues inherent to shell pipelines.
* **Method Dispatch:** Syntax `zobj_call “$instance_id” “method_name” “$@“` resolves the class hierarchy via `$functions` introspection (`zsh/parameter`), supporting single inheritance (e.g., `MultiSelectWidget` extends `BaseWidget`).
* **Lifecycle:** Standardized `constructor`, `measure`, `layout`, `render`, `handle_key`, and `destructor` methods on every widget class.

### 4.2 Dynamic Layout & Text Input Engine (`src/ui/layout/` & `src/ui/input/`)
* **Continuous Dynamic Resizing:** Trap `SIGWINCH` to set a dirty flag; on the next event loop tick (or immediate interrupt), query `$terminfo[cols]` / `$terminfo[lines]` (and `stty size` fallback), recalculate widget bounding boxes (`width`, `height`, `top`, `left`), resize `zcurses` windows, and redraw cleanly.
* **Bounded Scrolling Text Input (`text_buffer.zsh`):**
  * Dynamically sizes the visible input box width to fit within the parent dialog’s inner bounds.
  * Tracks full string content, cursor index (`cursor_pos`), and horizontal viewport offset (`scroll_offset`).
  * When text length exceeds the visible field width, smoothly scrolls the visible window horizontally as the user types or moves the cursor (`Left`, `Right`, `Home`, `End`, `Ctrl+A`, `Ctrl+E`).
  * Properly handles `Backspace`, `Delete`, `Ctrl+W` (delete word), `Ctrl+U` (clear line), and multi-byte UTF-8 character widths.

### 4.3 CLI Modes, Options & Rich Styled Help (`src/cli/`)
Every operational mode is accessible as a subcommand (`ztui <mode> [options]`).
* **Self-Documenting Styled Usage:** Invoking `ztui` with no arguments, `—help`, or invalid/missing required flags MUST print a **thorough, ANSI-colored and text-styled (`bold`, `underline`, `dim`, `reverse`) usage overview** tailored to that specific mode, detailing all flags, defaults, keyboard shortcuts, exit codes (`0` = OK/Yes, `1` = Cancel/No, `2` = Help/Extra, `130` = ESC/SIGINT), and pipeline examples.
* **Supported Modes:**
  1. `infobox` / `msgbox`: Information printout with optional scrollable viewport (`—scroll`), auto-dismiss timeout (`—timeout`), and custom button labels.
  2. `confirm`: Boolean select (`Yes` / `No`) with optional `—cancel-button`, `—default-no`, and customizable button text.
  3. `multiselect`: Checklist selection (`[X]` / `[ ]`) supporting `—min <N>` and `—max <N>` selection constraints, pre-selected defaults, live search/filter (`/`), and custom output delimiters (`—output-separator`).
  4. `choose` / `radiolist`: Single-item selection (`(o)` / `( )`) from arguments or piped `stdin`.
  5. `input` / `password`: Dynamic single-line text input with `—placeholder`, `—value`, `—char-limit`, `—password` (masked `*`), and regex validation (`—validate`).
  6. `numselect`: Numerical selector with `—min`, `—max`, `—step`, `—value`, supporting `Up`/`Down`/`+`/`-` (single step), `PageUp`/`PageDown` (large step), and direct numeric typing.
  7. `gauge` / `progress`: Reads integer percentages (`0–100`) and status messages (`XXX` blocks, `dialog`-compatible) from `stdin` to animate a progress bar.
  8. `spin`: Runs a command in the background while displaying a `zcurses` spinner animation.
  9. `tree`: Interactive hierarchical tree selector/editor (supports adding, deleting, renaming, and nesting nodes).
  10. `form`: Multi-widget composite dialog combining text inputs, boolean toggles, and numerical selectors.
  11. `run <file.ztui>`: Executes a declarative `.ztui` markup/script file.
  12. `lint <file.ztui>`: Validates a `.ztui` file or third-party plugin for syntax and layout errors.

### 4.4 Seamless Command Pipe Integration (`src/cli/pipe_ingestor.zsh`)
* TUI rendering attaches directly to `/dev/tty` for both reading keystrokes and writing `zcurses` output.
* `stdin` is read cleanly via `zsh/zselect` + `zsh/system` (`sysread`), allowing seamless piping of command outputs such as:
  ```zsh
  lsblk -d -n -o NAME,SIZE,MODEL | ztui multiselect —title “Select Target Disks” —min 1 —max 2
  ```
* Selected results are printed cleanly to `stdout` upon confirmation so they can be captured in variables (`SELECTED=$(...)`) or piped further downstream.

### 4.5 Custom Declarative TUI Language (`.ztui`) & Plugin System (`src/dsl/` & `src/plugins/`)
* **Declarative `.ztui` Language:** A clean, human-readable custom markup/scripting language (implemented via a pure-Zsh lexer, parser, and linter) enabling end users to define multi-screen wizards, conditional navigation, dynamic variables, and layout containers without writing boilerplate Zsh code.
* **Plugin Architecture:**
  * Plugins live in `~/.config/ztui/plugins/` or `./plugins/` as self-contained directories with a manifest (`plugin.ztui` or `manifest.zsh`).
  * Plugins can register **new custom widgets**, **new CLI subcommands**, **custom color themes**, and **event hooks** (`on_key`, `on_resize`, `on_validate`) using the public `plugin_api.zsh` class SDK.
  * Includes a built-in linter (`ztui lint`) that validates plugin manifests, hook signatures, and `.ztui` markup syntax before execution.

—

## 5. Flagship Reference Implementation & Integration Test: Calamares-Inspired Arch Linux Installer

To validate every aspect of the framework under real-world complexity, build a complete, interactive **Calamares-inspired Arch Linux Installer TUI** (`src/examples/arch_installer/`) powered entirely by `ztui` widgets, pipes, and `.ztui` workflows. *(Note: By default, run in safe dry-run/plan-generation mode unless `—apply` is explicitly passed, outputting a complete, auditable installation script and configuration manifest.)*

### Installer Wizard Modules (`src/examples/arch_installer/steps/`)
1. **Disk & Storage Selection (`step_disk_select.zsh`):** Pipes `lsblk` output into `ztui` selectors to choose target block devices, partition table scheme (GPT/MBR), and encryption (LUKS2) options.
2. **Partitioning, Swap & Memory Compression (`step_partitions.zsh`):**
   * Configure root (`/`) filesystem.
   * Configure **separate `/home`**: choose between a dedicated partition on the same disk, a completely separate block storage device, or a Btrfs subvolume.
   * Configure **Swap**: choose between a dedicated swap partition, a swapfile, or a dedicated `@swap` Btrfs subvolume (with `nocow` attributes).
   * Configure **zram / zswap**: interactive numerical & boolean selectors for `zram-generator` size ratios, compression algorithms (`zstd`, `lz4`), or `zswap` pool parameters.
3. **Interactive Btrfs Subvolume Tree Editor (`step_btrfs_layout.zsh`):**
   * Uses the `treeview_widget` to visually manage Btrfs subvolumes (defaulting to `@`, `@home`, `@log`, `@pkg`, `@snapshots`).
   * Allows the user to **add**, **remove**, **rename/modify**, **rearrange**, and **nest subvolumes** arbitrarily, along with per-subvolume mount options (`compress=zstd:1`, `noatime`, `ssd`, `discard=async`).
4. **Kernel & CPU-Specific Tweaks (`step_kernel_cpu.zsh`):**
   * Select kernels (`linux`, `linux-lts`, `linux-zen`, `linux-hardened`, `linux-cachyos`).
   * Auto-detect CPU vendor/microarchitecture (`/proc/cpuinfo`) and toggle microcode (`intel-ucode` / `amd-ucode`), CPU governor defaults, and mitigations/scheduler tweaks.
5. **GPU Configuration (`step_gpu_drivers.zsh`):**
   * Detect GPUs (`lspci` pipe) and select open-source vs. proprietary driver stacks (`mesa`, `nvidia-open`, `nvidia-dkms`, `vulkan-radeon`, `intel-media-driver`, Wayland/DRM KMS early loading).
6. **Build & System Performance Tuning (`step_performance.zsh`):**
   * **`makepkg.conf` Optimizer:** Configure `-march=native` / x86-64-v3/v4 flags, `MAKEFLAGS=“-j$(nproc)”`, Link-Time Optimization (`LTO`), and parallel compression (`zstd -T0`).
   * **Compiler Caching:** Toggle and configure `sccache` and/or `ccache` integration for `makepkg` and Rust/C++ builds.
   * **Kernel & `sysctl` Configs:** Toggle curated `/etc/sysctl.d/` profiles (VM swappiness, dirty ratios, BBR TCP congestion control, `inotify` watches, gaming/low-latency tweaks).
7. **Unofficial Arch User Repositories & AUR (`step_aur_repos.zsh`):**
   * Multi-select unofficial binary repositories (e.g., **Chaotic-AUR**, **CachyOS**, **EndeavourOS**) with automatic keyring/mirrorlist configuration, plus AUR helper selection (`paru`, `yay`, `pikaur`).
8. **Desktop Environment & Window Manager Selection (`step_desktops.zsh`):**
   * Multi-select one or multiple desktops/WMs (KDE Plasma, GNOME, Hyprland, Sway, Cosmic, XFCE, i3) with display manager (`sddm`, `gdm`, `ly`) and curated package group selection.
9. **Summary & Plan Generation (`step_summary.zsh` & `config_generator.zsh`):**
   * Displays a scrollable summary of all selections and generates the complete, deterministic Arch installation script and config files.

—

## 6. Autonomous Implementation Roadmap

Execute the build systematically in verifiable phases:

1. **Phase 1 — Core Runtime & OOP Foundation:** Implement `src/core/` (`bootstrap.zsh` with `zmodload` checks, `class_system.zsh`, `tty_io.zsh`, `error_handler.zsh`) and verify `zsh/curses` initialization and clean terminal restoration on exit/interrupt.
2. **Phase 2 — Viewport, Theme Engine & Input Buffer:** Implement dynamic `SIGWINCH` geometry management (`viewport_manager.zsh`), color capability detection (`capability_detector.zsh`), `dialog`-accurate theming (`dialog_classic.zsh`, `tty_monochrome.zsh`), and the horizontally-scrolling bounded `text_buffer.zsh`.
3. **Phase 3 — Widget Library & CLI Subcommands:** Build `BaseWidget` and all interactive widgets (`msgbox`, `confirm`, `inputbox`, `multiselect` with min/max constraints, `singleselect`, `numselect`, `gauge`, `spin`, `treeview`, `form`), wired to `src/cli/router.zsh`, `pipe_ingestor.zsh`, and styled `help_renderer.zsh`.
4. **Phase 4 — Declarative `.ztui` DSL & Plugin System:** Implement the pure-Zsh `.ztui` lexer, parser, linter, and runtime, plus `plugin_manager.zsh` and `plugin_api.zsh` with an example third-party plugin.
5. **Phase 5 — Arch Linux Installer Showcase & Verification:** Build the Calamares-inspired Arch installer in `src/examples/arch_installer/`, and verify all interactive workflows using `zsh/zpty` automated tests (and `zshdb` if available).
