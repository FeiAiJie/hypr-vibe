# Bar Plugins

The top bar is a managed list of plugins, not a fixed layout. Every pill
you see — the clock, volume, workspaces, battery, all of it — is a
plugin loaded the same way, including the built-in ones. There's no
special-cased "core" pill; writing your own plugin uses exactly the
mechanism the bar already uses for itself.

## Where plugins live

- **Built-in**: `modules/bar/plugins/<id>/`
- **Yours**: `~/.config/quickshell/plugins/<id>/`

Both locations are scanned the same way at startup — dropping a
correctly-structured folder into either one is enough, no registration
step. Your own plugins only need the second path; the first is where
this config's own built-ins live, for reference.

Each plugin is a folder containing:

```
<id>/
  manifest.json
  BarWidget.qml
```

## manifest.json

```json
{
  "schemaVersion": 1,
  "id": "yourname.widgetname",
  "name": "Display Name",
  "version": "1.0.0",
  "author": "Your Name",
  "description": "One line describing what this widget shows or does.",
  "kinds": ["bar-widget"],
  "entryPoints": { "barWidget": "BarWidget.qml" },
  "barWidget": {
    "displayName": "Display Name",
    "category": "Category",
    "defaultSection": "right",
    "allowMultiple": false
  }
}
```

| Field | Notes |
|---|---|
| `id` | Must be globally unique. Namespace it (`yourname.thing`) to avoid colliding with a built-in or someone else's plugin. |
| `kinds` | A list, not a single value — `bar-widget` is the only kind implemented today. `panel`, `overlay`, `menu`, `service`, and `bar` (a full bar replacement) are reserved in the schema for future use; a manifest declaring one of those today just won't do anything yet. |
| `entryPoints` | Maps each kind in `kinds` to a QML filename, relative to the plugin's own folder. |
| `barWidget.defaultSection` | One of `left`, `centerLeft`, `centerRight`, `right` — where this widget appears if nobody has placed it explicitly in `bar.json` yet. (Today, placement is entirely `bar.json`-driven regardless of this field — see below — but a future version may use it as the suggested default when a widget is first discovered.) |
| `barWidget.allowMultiple` | Whether more than one instance of this widget can appear in the bar at once. Not yet enforced — documented for forward compatibility. |

## BarWidget.qml

This is a normal QML component. It gets loaded dynamically, so it
should be self-contained: don't assume anything about where it's
instantiated beyond the conventions below.

**Every widget should expose:**

```qml
property real barScale: 1.0
```

The bar passes its own current scale factor through this property so
your widget's icons/text/padding stay visually consistent with
everything else on the bar across different monitor pixel densities.
Scale your own sizes by it — see any built-in plugin's `BarWidget.qml`
for the pattern (`Math.round(16 * barScale)`, etc.).

**If your widget is clickable**, declare:

```qml
signal activated()
```

...and emit it from a `MouseArea`'s `onClicked`. What happens when it
fires is entirely up to whatever hosts the bar — your widget has no
business calling into the host's drawer/menu/whatever directly, since
you don't know what that host even looks like. Declare the signal even
if you expect most hosts to ignore it; a widget with no interaction at
all can declare `signal activated()` and simply never emit it, which
avoids "no signal of that name" warnings from a generic host delegate
that wires up every loaded widget's `activated()` unconditionally.

**If your widget needs other bar-provided context**, these property
names are recognized and forwarded if your widget declares them (none
are required — a host binds them defensively, only if present):

| Property | What it is |
|---|---|
| `isSecondarySlot` | `true` when this bar instance is on a non-primary monitor — useful if your widget should render differently (or not at all) there. |
| `screen` | The Quickshell `ShellScreen` this bar instance is on. |
| `barHeight` | The bar's actual pixel height on this monitor (already accounts for physical pixel density — see `barScale` above for the more common case). |
| `screenScale` | The inverse of `barScale`, used by drawer/panel-style content that scales opposite to the bar itself. Most widgets want `barScale`, not this. |
| `vertical` | `true` when the bar is docked on `"left"` or `"right"` edge so widgets can switch to a vertical layout. |
| `drawerOpen` | Whether the host's own drawer/menu is currently open — only relevant to something like a collapse/expand indicator. |

## Example: the built-in clock

`modules/bar/plugins/omarchy.clock/` is the simplest real example —
read it alongside this doc. It wraps an existing `Clock.qml` component,
forwards `barScale`, and re-emits that inner component's own click as
`activated()`. `omarchy.weather` is a slightly richer example that computes
its own display state (`root.vibe.state`) rather than reading it from
the bar, which is the right call whenever your widget's data doesn't
depend on anything the bar itself provides.

## bar.json — placement and order

Which widgets appear where, and in what order, is controlled by
`~/.config/quickshell/bar.json` — not by anything in your plugin. This
file is what you'd copy to another machine, or share with someone else
running this rice, to reproduce your exact bar arrangement.

```json
{
  "position": "top",
  "monitors": {},
  "layout": {
    "left": [ { "id": "omarchy.arch-logo" }, { "id": "omarchy.workspaces" } ],
    "centerLeft": [ { "id": "workspace-apps" } ],
    "centerRight": [],
    "right": [ { "id": "omarchy.volume" }, { "id": "yourname.widgetname" } ]
  }
}
```

- The four section names (`left`/`centerLeft`/`centerRight`/`right`)
  are fixed; `left` and `right` sit at the bar's outer edges, while
  `centerLeft` and `centerRight` sit centered in the left and right halves
  between them.
- Within a section, array order is render order.
- `position` is `"top"`, `"bottom"`, `"left"`, or `"right"` — which screen
  edge the bar attaches to. `monitors` can override this per monitor by name:
  `"monitors": { "<MONITOR-NAME>": { "position": "bottom" } }`. Always retain
  a valid `"layout"` object when editing `bar.json` (an empty layout renders
  an empty bar).
- If this file doesn't exist, or fails to parse, the bar falls back to
  a built-in default that reproduces the stock arrangement — nothing
  breaks, you just don't get your customization until the file is
  valid.
- Per-instance inline configuration on a layout entry (e.g. a clock
  format string) isn't read by anything yet, but the schema reserves
  space for it — a future widget can read extra keys on its own
  `bar.json` entry once that's wired up.

## What's not here yet

There's no CLI for installing, cloning, or validating plugins, and no
plugin marketplace — this is a from-scratch authoring guide, not an
install pipeline. If you've written a plugin and want it alongside the
built-ins, drop it in `~/.config/quickshell/plugins/<id>/` and add its
id to `bar.json` yourself.
