# CHAD-ZUI Plugin Development Guide

Plugins extend ztui with new widgets, commands, themes, and hook
handlers. A plugin is a directory; ztui discovers, validates, and
loads it with the pure-Zsh implementation in `src/plugins/`
(`plugin_manager.zsh`, `hook_registry.zsh`, `plugin_api.zsh`).

> **Trust:** loading a plugin sources its code with full privileges —
> a plugin can do anything ztui can. Only load plugins you trust, from
> authors you trust. There is no sandbox.

## 1. Layout and discovery

A plugin lives in one of:

- `~/.config/ztui/plugins/<name>/` (per-user plugins), or
- `./plugins/<name>/` (project-local plugins), or
- any directory in `$ZTUI_PLUGIN_DIR` (colon-separated, like `$PATH`).

A directory counts as a plugin when it contains `manifest.zsh` or
`plugin.ztui`. `ztui_plugin_discover` scans those roots and fills the
global array `ZTUI_PLUGINS` with the plugin directories it finds.
`ztui_plugin_dirs` prints the search roots themselves.

A typical plugin:

```
my-plugin/
  manifest.zsh          # or plugin.ztui
  init.zsh              # sourced at load time (optional)
  widgets/
    MyWidget.zsh        # widget class files (optional)
```

## 2. The manifest

Two formats, same keys. `manifest.zsh` sets the global associative
array `ZTUI_PLUGIN_MANIFEST`:

```zsh
# manifest.zsh
typeset -g -A ZTUI_PLUGIN_MANIFEST=(
  name        "my-plugin"
  version     "1.0.0"
  description "Greets the user from a widget."
  author      "Derek <sderek02@gmail.com>"
  hooks       "pre_render, on_select"
  commands    "my-hello"
  widgets     "Greeting"
  themes      "my-theme"
)
```

`plugin.ztui` is the same manifest written in the DSL (see
`docs/DSL_SPECIFICATION.md`):

```ztui
plugin "my-plugin" {
  version = "1.0.0"
  description = "Greets the user from a widget."
  author = "Derek <sderek02@gmail.com>"
  hooks = "pre_render, on_select"
  commands = "my-hello"
  widgets = "Greeting"
  themes = "my-theme"
}
```

Keys:

| Key | Required | Format |
| --- | -------- | ------ |
| `name` | yes | `^[A-Za-z0-9][A-Za-z0-9_-]*$` |
| `version` | yes | SemVer `MAJOR.MINOR.PATCH` (numbers only) |
| `description` | no | free text |
| `author` | no | free text |
| `hooks` | no | comma-separated hook names (see §3) |
| `commands` | no | comma-separated command names, `^[A-Za-z][A-Za-z0-9_-]*$` |
| `widgets` | no | comma-separated widget names; each needs `widgets/<Name>.zsh` |
| `themes` | no | comma-separated theme names, registered at load from `themes/<name>.zsh` in the plugin directory |

`ztui_plugin_validate <dir>` checks exactly these rules and returns
1 with the problems in `ZTUI_PLUGIN_ERRORS` (`"0: message"` lines)
when any fail. A declared widget whose `widgets/<Name>.zsh` does not
exist (and which is not already registered) is a validation error.

## 3. Hooks

The known hooks are `pre_render`, `post_input`, `on_select`,
`on_resize`, and `on_validate`. A hook handler is an ordinary zsh
function; it receives the hook's arguments (widget type and label for
the render/input hooks, the selected value for `on_select`).

```zsh
ztui_hook_register <hook> <function>   # returns 1 for an unknown hook
ztui_hook_unregister <hook> <function> # returns 1 when not registered
ztui_hook_list [hook]                  # prints "hook: fn" lines
ztui_hook_known <hook>                 # returns 0 when the hook exists
ztui_hook_fire <hook> [args...]        # run all handlers in order
```

Firing collects results in the global array `ZTUI_HOOK_RESULTS`
(`"fn:status"` entries, in registration order). `on_validate` is
special: `ztui_hook_fire on_validate ...` returns 1 when any handler
returns non-zero — a veto. The other hooks always return 0.

`ztui_dsl_run` fires `pre_render` before each widget is shown,
`post_input` after it finishes, and `on_select` after a selection
result is bound, so plugins can observe (and, via `on_validate`,
veto) a wizard's progress.

## 4. The SDK (`plugin_api.zsh`)

`ZTUI_PLUGIN_API_VERSION` is currently `1`. `ztui_plugin_require`
guards on it and on feature availability:

```zsh
ztui_plugin_require <feature> [version]  # 0 when available
# features: ztui-api, hooks, widgets, dsl, plugins
```

Other SDK functions (all print usage to stderr and return 2 when
called with too few arguments):

```zsh
ztui_plugin_version                     # prints the API version
ztui_plugin_log <message>               # stderr, tagged "[<plugin>]"
ztui_plugin_register_widget <name> <class>
  # <class> must already be defined (<Class>_constructor exists).
  # The widget becomes usable as the DSL type <name>.
ztui_plugin_register_command <name> <function>
  # <function> must exist; records the name -> function mapping in
  # ZTUI_PLUGIN_COMMANDS for the CLI router to dispatch. (No router
  # dispatch exists yet in this scaffold: call the function directly,
  # or resolve it with ztui_plugin_command_fn.)
ztui_plugin_register_hook <hook> <function>
  # same as ztui_hook_register; validates the hook name first.
ztui_plugin_register_theme <name> <file>
  # registers a theme file under <name>.
ztui_plugin_set <key> <value>           # store plugin config
ztui_plugin_get <plugin> <key>          # print a config value
ztui_plugin_get <key>                   # ...of the plugin being loaded
ztui_plugin_widget_class <name>         # print the class for a widget
ztui_plugin_command_fn <name>           # print the function for a command
```

During `init.zsh`, `ZTUI_PLUGIN_CURRENT` holds the plugin being
loaded, which is what makes the one-argument `ztui_plugin_get` and
the `[<plugin>]` log tag work.

## 5. Loading

```zsh
ztui_plugin_load <dir>       # validate, then load; 0 on success
ztui_plugin_load_all         # load every discovered plugin; returns 1
                             # when any failed, but keeps loading the rest
ztui_plugin_list             # print "name (dir)" per discovered plugin
ztui_plugin_loaded <name>    # returns 0 when the plugin is loaded
```

Loading a plugin, in order:

1. validates the manifest (`ztui_plugin_validate`);
2. sources `widgets/*.zsh` (each file defines one widget class);
3. registers the manifest's themes;
4. sources `init.zsh` with `ZTUI_PLUGIN_CURRENT` set to the plugin
   name — this is where the plugin calls the `ztui_plugin_register_*`
   functions and stores its config with `ztui_plugin_set`;
5. records the plugin in `ZTUI_PLUGINS_LOADED`.

On failure, `ZTUI_PLUGIN_ERRORS` explains why and the plugin is not
recorded as loaded. `ztui_plugin_load_all` reports each failure to
stderr and continues with the next plugin.

## 6. Example plugin

A minimal greeting plugin: a widget, a command, and a hook.

```
demo/
  plugin.ztui
  init.zsh
  widgets/DemoWidget.zsh
```

`plugin.ztui`:

```ztui
plugin "demo" {
  version = "1.0.0"
  description = "Demo greeting widget."
  hooks = "pre_render, on_validate"
  commands = "demo-hello"
  widgets = "DemoWidget"
}
```

`widgets/DemoWidget.zsh` (a widget class is a set of
`<Class>_<method>` functions; the constructor receives the instance
id and its `key=value` arguments — see `src/ui/widgets/` for the
conventions, and `BaseWidget` for the shared helpers):

```zsh
# widgets/DemoWidget.zsh — a widget that shows a greeting.
emulate -L zsh
setopt localoptions

DemoWidget_constructor() {
  emulate -L zsh
  setopt localoptions
  local id=$1
  shift
  BaseWidget_constructor "$id" "$@"
  ZOBJ_RESULT=none
  return 0
}

DemoWidget_measure() {
  emulate -L zsh
  setopt localoptions
  zobj_set "$1" w 40
  zobj_set "$1" h 5
  return 0
}

DemoWidget_render() {
  emulate -L zsh
  setopt localoptions
  local id=$1 win=$2
  BaseWidget_render "$id" "$win"
  local greeting
  greeting=$(ztui_plugin_get demo greeting 2>/dev/null) || greeting="hi"
  ztui_widget_text "$win" 2 2 "Demo says: $greeting"
  return 0
}

DemoWidget_handle_key() {
  emulate -L zsh
  setopt localoptions
  case $2 in
    enter) ZOBJ_RESULT=ok ;;
    esc)   ZOBJ_RESULT=cancel ;;
    *)     ZOBJ_RESULT=none ;;
  esac
  return 0
}
```

`init.zsh` (sourced at load time, with `ZTUI_PLUGIN_CURRENT=demo`):

```zsh
# init.zsh — register the widget, command, and hooks.
emulate -L zsh
setopt localoptions

ztui_plugin_set greeting "hi"

demo_hello() {
  print -r -- "demo says: $(ztui_plugin_get demo greeting)"
}

demo_pre_render() {
  ztui_plugin_log "about to render $1 ($2)"
}

demo_veto_empty() {
  # on_validate handler: veto when the value is empty.
  [[ -n ${2:-} ]]
}

ztui_plugin_register_widget Demo DemoWidget
ztui_plugin_register_command demo-hello demo_hello
ztui_hook_register pre_render demo_pre_render
ztui_hook_register on_validate demo_veto_empty
```

Install it as `~/.config/ztui/plugins/demo/`, then:

```zsh
ztui_plugin_discover            # fills ZTUI_PLUGINS; check it with print ${ZTUI_PLUGINS[*]}
ztui_plugin_validate ~/.config/ztui/plugins/demo   # rc 0
ztui_plugin_load ~/.config/ztui/plugins/demo       # rc 0
ztui_plugin_list                # demo (~/.config/ztui/plugins/demo)
ztui_plugin_loaded demo         # rc 0
demo_hello                      # demo says: hi (the registered
                                # function; router dispatch of the
                                # "demo-hello" name is not wired yet)
```

## 7. API stability

`ZTUI_PLUGIN_API_VERSION` is `1`. A future breaking change to the
SDK bumps it; plugins should call
`ztui_plugin_require ztui-api 1` (or the version they need) in
`init.zsh` and refuse to load when it returns non-zero. Additive
changes (new hooks, new SDK functions) do not bump the version.
