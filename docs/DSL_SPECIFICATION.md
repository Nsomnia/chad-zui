# CHAD-ZUI DSL Specification

The `.ztui` language is a small declarative language for describing
multi-screen terminal wizards. A `.ztui` file is parsed by the pure-Zsh
implementation in `src/dsl/` (`lexer.zsh`, `parser.zsh`, `linter.zsh`,
`runtime.zsh`) and executed by `ztui_dsl_run`. This document matches
that implementation exactly; where the prose and the code disagree,
the code wins and this document is a bug.

## 1. File layout

A `.ztui` file is a sequence of top-level declarations, one per line
(although a declaration may span lines inside `{ ... }` and `[ ... ]`).
Blank lines are ignored. Comments start with `#` and run to the end of
the line, except inside a double-quoted string.

```ztui
# a comment
set theme = "dialog_classic"

screen "Welcome" {
  msgbox "Hello" {
    text = "Welcome to the demo wizard."
  }
}
```

A semicolon (`;`) may follow any property or declaration; it is
optional and otherwise ignored.

## 2. Lexical rules

The lexer (`ztui_dsl_tokenize`) produces one `type:value` token per
lexeme, plus a parallel line-number array. Token types:

| Type | Lexeme |
| ---- | ------ |
| `screen`, `set`, `plugin`, `include` | keywords (their own token types) |
| `string` | `"..."` (see below) |
| `number` | `-?[0-9]+(\.[0-9]+)?` |
| `bool` | `true`, `false` |
| `ident` | `[A-Za-z_][A-Za-z0-9_-]*` (and anything else word-like) |
| `lbrace` / `rbrace` | `{` / `}` |
| `lbracket` / `rbracket` | `[` / `]` |
| `equal` | `=` |
| `comma` | `,` |
| `semicolon` | `;` |
| `eof` | end of file |
| `error` | any character that starts no valid token |

Strings are double-quoted. The escapes `\"`, `\\`, `\n`, and `\t`
are resolved to `"`, `\`, newline, and tab. Any other `\x` sequence
is a lex error. A string is never split across lines: an unterminated
string is a lex error, and lexing continues after it so that the
remaining errors are still reported. A `#` inside a string is literal.

Numbers are integers or decimals, optionally negative. `true` and
`false` are booleans, not idents. Anything else word-like is an
identifier (used for widget types, theme names, and unquoted values).

## 3. Grammar

```
file        := declaration*
declaration := screen_decl | set_decl | include_decl | plugin_decl
screen_decl := 'screen' string '{' widget_decl* '}'
widget_decl := ident string '{' property* '}'
property    := ident '=' value ';'?
set_decl    := 'set' ident '=' value ';'?
include_decl:= 'include' string ';'?
plugin_decl := 'plugin' string '{' property* '}'
value       := string | number | bool | ident | list
list        := '[' (value (',' value)*)? ']'
```

Notes:

- A widget's first string is its label (shown as the window title);
  a screen's first string is its name (used by `next` jumps).
- Properties are `key = value` pairs inside a widget or `plugin`
  block. Duplicate property keys inside one widget are a lint error.
- Lists are flat: a list element may be a string, number, bool, or
  ident, but not another list.
- `include "file"` records the file name in the AST; the parser does
  **not** read the included file (inclusion is resolved by the caller).
- The parser does **not** stop at the first error: a lex error is
  recorded and parsing continues with the remaining tokens, so
  `ztui_dsl_lint` reports every problem it can find in one pass.

## 4. Values and kinds

Every parsed value carries a kind, used by the linter and the runtime:

| Kind | Source | Stored as |
| ---- | ------ | --------- |
| `string` | `"..."` | the unescaped text |
| `number` | `12`, `-3`, `1.5` | the literal text |
| `bool` | `true`, `false` | the literal text |
| `ident` | `bare_word` | the literal text |
| `list` | `[ "a", "b" ]` | items joined with `$'\x1f'` |

Kind mismatches are lint errors (for example `char_limit = "ten"`,
or `min = "low"`). Where a widget expects a boolean, the runtime
converts `true`/`false` to `1`/`0` before passing it to the widget.

## 5. Top-level declarations

### `screen "Name" { ... }`

Defines one screen: an ordered list of widgets, run top to bottom.
Screen names must be unique (a duplicate is a lint error). A screen
with no widgets is a lint warning. Screens run in file order unless
a widget's `next` property jumps elsewhere (see §7).

### `set key = value`

Sets a variable before any screen runs. The runtime seeds
`ZTUI_DSL_VARS` from these. The special key `theme` names a theme to
apply with `ztui_theme_apply` when that function exists, e.g.
`set theme = "dialog_classic"`. Any other key is a plain variable
that later screens may read; a duplicate `set` key is a lint error.

### `include "file"`

Records an include in the AST (`include:<n>:file`). The file is not
read by the parser.

### `plugin "name" { ... }`

A plugin manifest written in the DSL (see
`docs/PLUGIN_DEVELOPMENT.md`). The block holds `key = value`
properties; the same keys are recognised as in `manifest.zsh`.

## 6. Widgets

A widget is `type "label" { props }`. The type must be one of the
twelve below; an unknown type is a lint error. `label` is shown as
the window title. Every widget accepts the common properties `var`
and `next` (see §7) and `title` (overrides the label as the window
title). Required properties are marked **(required)**; anything else
is optional.

| Type | Widget class | Properties | Required |
| ---- | ------------ | ---------- | -------- |
| `msgbox` | MsgBoxWidget | `text`, `scroll`, `timeout`, `title` | `text` |
| `confirm` | ConfirmWidget | `text`, `yes_label`, `no_label`, `cancel_button`, `default_no`, `title` | `text` |
| `input` | InputBoxWidget | `text`, `placeholder`, `value`, `char_limit`, `password`, `validate`, `title` | — |
| `password` | InputBoxWidget | `text`, `placeholder`, `value`, `char_limit`, `validate`, `title` | — |
| `multiselect` | MultiSelectWidget | `items`, `selected`, `min`, `max`, `output_separator`, `title` | `items` |
| `choose` | SingleSelectWidget | `items`, `selected`, `title` | `items` |
| `radiolist` | SingleSelectWidget | `items`, `selected`, `title` | `items` |
| `numselect` | NumSelectWidget | `min`, `max`, `step`, `value`, `title` | `min`, `max` |
| `gauge` | GaugeWidget | `text`, `percent`, `title` | — |
| `spin` | SpinnerWidget | `command`, `text`, `title` | `command` |
| `tree` | TreeViewWidget | `items`, `selected`, `title` | `items` |
| `form` | FormWidget | `fields`, `title` | `fields` |

Property meanings (and how the DSL name maps to the real widget prop,
when it differs):

- `text` — the message or prompt. For `confirm` it becomes the
  widget's `message`; for `input`/`password` it becomes the widget's
  `label` (the prompt above the field); for `gauge`/`spin` it becomes
  the widget's `label`.
- `items` — a list of labels. Passed to the widget newline-joined
  (that is what the widgets split on). For `tree` the items become
  the widget's `nodes` (`0|1|<label>` lines); an item containing `=`
  is safe, because it travels inside the `nodes` value.
- `selected` — for `multiselect`, a bitmask string such as `"101"`;
  for `choose`/`radiolist` it is accepted but ignored by the widget
  (the cursor always starts at the first item).
- `min` / `max` — numeric bounds. The linter errors when `min > max`.
- `char_limit` — maximum input length; must be greater than 0.
- `password` — `true` masks input with `*`. The `password` widget
  type always masks, whatever this is set to.
- `validate` — a regex the entered value must match on Enter
  (checked by `pcre_compile` at lint time, so an invalid regex is a
  lint error).
- `output_separator` — for `multiselect`, the string joining the
  chosen labels in the result; becomes the widget's `separator`
  (default: a newline).
- `scroll` / `timeout` — for `msgbox`: `scroll = true` enables
  scrolling (any key dismisses otherwise); `timeout` is seconds
  before the box dismisses itself (0 = wait forever).
- `yes_label` / `no_label` — button labels for `confirm` (defaults
  `Yes` / `No`; combined into the widget's `labels`). `cancel_button
  = true` appends a Cancel button (`include_cancel`). `default_no =
  true` starts focus on No. The confirm result is `yes`, `no`, or
  `cancel`.
- `percent` — for `gauge`, 0–100.
- `command` — for `spin`, a shell string run in the background while
  the spinner animates. A non-zero exit aborts the wizard; ESC kills
  the command and aborts.
- `fields` — for `form`, a list of field specs, one per line, in the
  form `key|type|label|value|opts|min|max|step` where `type` is
  `input`, `toggle`, or `numselect`. Field values must not contain
  `|`. On submit, each field's value is bound to its `key` variable.
- `value` — the initial value for `input`/`password`/`numselect`.

### Widget results

When a widget finishes, its result is bound to its variable (§7):

| Widget | Result bound to the variable |
| ------ | ---------------------------- |
| `msgbox`, `gauge` | nothing (they only display) |
| `confirm` | `yes`, `no`, or `cancel` |
| `input`, `password`, `choose`, `radiolist`, `numselect`, `tree` | the entered/selected text |
| `multiselect` | the chosen labels, joined with `output_separator` (default: newline) |
| `spin` | nothing (a failed command aborts the run instead) |
| `form` | each field's `key` is bound to its value |

ESC (cancel) on any widget except `gauge` aborts the whole run.
ESC on a `gauge` dismisses it and the run continues — it is the only
way to leave a gauge screen.

## 7. Variables and flow

- `var = "name"` on a widget names the variable its result is bound
  to. Without `var`, the variable name is the widget label slugified
  (lowercased, non-alphanumerics become `_`, e.g. `Pick a colour` →
  `pick_a_colour`).
- `next = "Screen name"` on a widget jumps to that screen after the
  widget finishes. The target must be an existing screen (a dangling
  `next` is a lint error). A jump counts as one step; the runtime
  aborts after 1000 steps to stop infinite `next` loops.
- Without `next`, screens run in file order. A screen's widgets run
  in order; a widget that is cancelled aborts the run.

## 8. The linter

`ztui_dsl_lint <file>` prints one `file:line: severity: message`
line per finding to stdout and returns 0 when there are no errors
(warnings are allowed), 1 when there are errors, 2 when the file
cannot be read. It checks, in one pass:

- lex and parse errors (with the line they occurred on);
- duplicate screen names, duplicate `set` keys, duplicate properties;
- unknown widget types and unknown properties for a known type;
- missing required properties;
- empty screens (warning), empty lists;
- dangling `next` targets;
- `min > max`, `char_limit <= 0`;
- wrong value kinds for a property;
- unknown theme names (a `set theme` whose value is not a known
  theme — currently `dialog_classic`, `tty_monochrome`, `modern_dark`);
- `validate` regexes that do not compile (via `pcre_compile`).

## 9. The runtime

`ztui_dsl_run <file>` lints first (a lint failure returns 2), seeds
variables from `set`, applies `theme` when `ztui_theme_apply` exists,
then runs the screens. Each widget runs through its widget class and
`ztui_event_loop` when those exist; otherwise a plain-text fallback
driver runs on stdin/stdout (it prints prompts to stderr and reads
answers from fd 0, or from `/dev/tty` when stdin is not a terminal).
The fallback stores multiselect results newline-joined, exactly like
the real widget.

Hooks fire around each widget when the hook registry is loaded:
`pre_render` before the widget is shown, `post_input` after it
finishes, and `on_select` after a selection result is bound.

`ZTUI_DSL_VARS` (a global associative array) holds every bound
variable after the run; `ZTUI_RESULT` holds the last widget result
(`ok`, `cancel`, `select:<value>`, `quit`, `timeout`).

Exit status: 0 when every screen completed, 1 when a widget was
cancelled or a command failed, 2 when the file could not be linted
or parsed.

## 10. The parser's AST

`ztui_dsl_parse <file>` fills the global associative array
`ZTUI_DSL_AST`. Keys (all values are strings):

```
screen_count, set_count, plugin_count, include_count
screen:<n>:name, screen:<n>:line, screen:<n>:widget_count
screen:<n>:widget:<m>:type, ...:label, ...:line, ...:prop_count
screen:<n>:widget:<m>:prop:<k>:key, ...:value, ...:kind, ...:line
set:<n>:key, set:<n>:value, set:<n>:kind, set:<n>:line
plugin:<n>:name, plugin:<n>:line, plugin:<n>:prop_count, plugin:<n>:prop:<k>:key/value/kind/line
include:<n>:file, include:<n>:line
```

Helpers: `ztui_dsl_ast_get <key>` prints one value,
`ztui_dsl_widget_prop <screen> <widget> <key>` prints one property
value (or returns 1), `ztui_dsl_screen_index <name>` prints the
1-based screen index (or returns 1). The lexer exposes
`ztui_dsl_tokenize <file>` (`ZTUI_DSL_TOKENS`, `ZTUI_DSL_TOKEN_LINES`,
`ZTUI_DSL_ERRORS`) and `ztui_dsl_tokenize_text <text>`.

## 11. Complete example

This file is valid: `ztui_dsl_lint` returns 0 on it, and
`ztui_dsl_run` executes it (msgbox → confirm → choose → number →
multi-select → tree → form → spinner → gauge).

```ztui
# demo.ztui — a tour of every widget type.
set theme = "dialog_classic"
set app = "ztui-demo"

screen "Welcome" {
  msgbox "Hello" {
    text = "Welcome to the demo wizard."
  }
  confirm "Proceed?" {
    text = "Shall we continue?"
    yes_label = "Let's go"
    no_label = "Not yet"
    var = "proceed"
    next = "Pick"
  }
}

screen "Pick" {
  choose "Colour" {
    items = ["red", "green", "blue"]
    var = "colour"
  }
  numselect "Count" {
    min = 1
    max = 10
    step = 1
    value = 3
    var = "count"
  }
  multiselect "Extras" {
    items = ["vim", "git", "htop"]
    min = 0
    max = 3
    output_separator = ", "
    var = "extras"
  }
}

screen "Tree" {
  tree "Layout" {
    items = ["@", "@home", "@snapshots"]
    var = "subvol"
  }
}

screen "Form" {
  form "Your details" {
    fields = ["name|input|Your name|||||", "lto|toggle|Use LTO|1||||"]
    var = "form"
  }
}

screen "Work" {
  spin "Crunching" {
    command = "sleep 1"
    text = "Crunching numbers"
  }
  gauge "Progress" {
    text = "Installing packages"
    percent = 42
  }
}

screen "Bye" {
  msgbox "Done" {
    text = "All screens complete. Press Enter to exit."
  }
}
```

Notes on the example:

- `proceed` is `yes` or `no`; the `next` jump skips nothing here
  (the next screen in order is already `Pick`), it is shown for
  the syntax.
- `extras` is `", "`-joined because of `output_separator`; without
  it the result would be newline-joined.
- The form binds `name` and `lto` (the `toggle` starts at `1`).
- The spinner runs `sleep 1` in the background; a failing command
  aborts the run. The gauge is dismissed with ESC.
