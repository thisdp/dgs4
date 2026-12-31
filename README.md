# DGS 4

**English** | [简体中文](README.zh-CN.md) | [العربية](README.ar.md) | [Русский](README.ru.md)

A dxGUI library for [Multi Theft Auto: San Andreas](https://multitheftauto.com/), by thisdp. It is the successor of [DGS 3](https://github.com/thisdp/dgs): scripts written for DGS 3 keep working, and the drawing, layout and text code underneath is new.

![Window, rich text, shadow and layout](docs/example.png)

*Drawn by the offline simulator in `tests/sim` from the examples below; fonts look a little different in the game.*

## Features

- **Controls**: window, button, label, image, edit, memo, grid list, combo box, tab panel, menu, scroll pane, scale pane, check box, radio button, switch, progress bar, selector, browser, and images, lines, text and whole interfaces in the 3D world.
- **Only changes are redrawn**: an element records its draw calls and repeats them until something about it changes.
- **CSS-like values**: positions and sizes in `%`, `vw`, `vh`, `em`, `rem` and `fr`; colors as `"#73E2C9"`, `"rgba(...)"` or `"gold"`; `text-shadow` and `box-shadow` syntax; flex and grid layouts.
- **Style sheets**: CSS rules with classes, `:hover`, variables and transitions; rounded corners, borders and gradients on every control.
- **Rich text**: color, font, size, background, shadow, images and clickable links inside one text.
- **Arabic and bidirectional text**: letters are joined and ordered by DGS. Pass the text in its normal order.
- **Loaded when needed**: a component's code runs the first time a script uses it.

## Installation

1. Download the repository and put it in your server's `resources` folder as `dgs`. Keep that name, other scripts look for it.
2. Run `refresh`, then `start dgs`.
3. Optional, for updates: `aclrequest allow dgs function.fetchRemote`

It needs MTA:SA 1.6.0 (build 21938) or newer.

## Quick start

In a client script of your own resource:

```lua
loadstring(exports.dgs:dgsImportFunction())()
showCursor(true)

local window = dgsCreateWindow(40, 40, 320, 210, "Hello DGS", false)
local button = dgsCreateButton(0.25, 0.6, 0.5, 0.2, "Click me", true, window)
addEventHandler("onDgsMouseClickUp", button, function(mouse)
    if mouse == "left" then dgsSetText(button, "Clicked!") end
end, false)
```

Function names and arguments are those of DGS 3, so the [DGS wiki](https://wiki.mtasa.com/wiki/Resource:DGS) applies here too.

### Rich text

```lua
local title = dgsCreateLabel(400, 40, 320, 40, "", false)
dgsSetText(title, {
    { text = "Rich ", color = "#73E2C9" },
    { text = "text", bold = true, background = "rgba(255, 255, 255, .15)" },
    { text = "  مرحبا بالعالم", color = "gold" },
})
dgsSetProperty(title, "shadow", "0 2px 6px rgba(0, 0, 0, .8)")
```

#### Links

```lua
local help = dgsCreateLabel(400, 80, 320, 24, "", false)
dgsSetText(help, {
    { text = "Open " },
    { text = "the manual", link = "manual:start" },
    { text = " or " },
    { text = "press here", link = "manual:keys" },
})
dgsSetProperty(help, "linkColor", "#73E2C9")    -- or `link-color` in a style sheet
addEventHandler("onDgsTextLinkClick", help, function(target, mouseButton)
    if mouseButton == "left" then dgsSetText(help, "Clicked " .. target) end
end, false)
```

A segment with `link = "target"` is a link. While the mouse is over it the cursor is the hand pointer and the link is underlined; clicking it fires `onDgsTextLinkClick(target, mouseButton)` on that element (`mouseButton` is `"left"`, `"right"` or `"middle"`). Wrapped links work on every line, scroll panes only accept clicks on the visible part, and right-to-left text uses the same layout as drawing. A link keeps its own `color` when it has one; otherwise it uses the element's `linkColor` (CSS `link-color`), or the normal text color. `:link` is not a selector — a style sheet sets element properties, so use `link-color` on the label or `color` on the link segment.

### Colors, shadows and units

```lua
local card = dgsCreateButton(400, 100, 320, 60, "Shadow", false)
dgsSetProperty(card, "color", { "#2B303D", "#3A4152", "#1E222B" })     -- normal, hover, click
dgsSetProperty(card, "boxShadow", "0 8px 22px 2px rgba(0, 0, 0, .6)")
dgsSetPosition(card, 400, "35%", false)
```

### Layout

```lua
local box = dgsCreateLayout(400, 200, 320, 50, "row", false)
dgsSetProperty(box, "gap", 8)
for i, size in ipairs({ "1fr", 60, "2fr" }) do
    local item = dgsCreateButton(0, 0, 50, 50, tostring(size), false, box)
    dgsSetSize(item, size, 50, false)
end
```

`"row"` and `"column"` follow CSS flex, `"grid"` follows CSS grid. `"horizontal"` and `"vertical"` behave as in DGS 3.

### Style sheets

```lua
dgsAddStyleSheet([[
    :root             { --accent: #73E2C9; --panel: #1B2030; color: #D8DEE9 }
    .card             { background-color: var(--panel); border: 1px solid #3A4152; border-radius: 14px;
                        padding: 14px; gap: 10px; box-shadow: 0 8px 22px rgba(0, 0, 0, .6) }
    .card label       { font-size: 1.4em; height: 28px }
    .card button      { height: 36px; border-radius: 8px; background-color: #2B303D;
                        transition: background-color 150ms }
    .card button:hover    { background-color: #3A4152 }
    .card button.primary  { background: linear-gradient(90deg, #73E2C9, #3BA7FF); color: #10131A }
    button:disabled   { opacity: .4 }
]])

local card = dgsCreateLayout(40, 40, 260, 200, "column", false)
dgsAddClass(card, "card")
dgsCreateLabel(0, 0, 0, 0, "Join the race?", false, card)
local join = dgsCreateButton(0, 0, 0, 0, "Join", false, card)
dgsAddClass(join, "primary")
dgsCreateButton(0, 0, 0, 0, "Spectate", false, card)
dgsSetEnabled(dgsCreateButton(0, 0, 0, 0, "Leave", false, card), false)
dgsSetCSS(dgsCreateButton(340, 60, 200, 40, "one element", false), "border: 2px solid gold; border-radius: 20px 4px")
```

![Card styled with CSS](docs/css.png)

Selectors can use types, `.class`, `#id` (the `id` property), `[name=value]`, `>`, `+`, `~`, `:hover`, `:active`, `:focus`, `:checked`, `:disabled`, `:nth-child()` and `:not()`. A declaration sets the DGS property of the same name in camelCase, so `row-height` is `rowHeight`; when it no longer applies, the property gets its earlier value back. Attribute selectors also know `^=`, `$=`, `*=`, `~=` and `|=`. Lengths can be `px`, `%`, `em`, `rem`, `vw`, `vh`, `calc()`, `min()`, `max()` and `clamp()`; `margin`, `padding` and `gap` take no percentages. `font-weight: bold`, and `bold = true` in rich text, work with every font: fonts from `dgsCreateFont` are loaded once more as bold, while fonts whose file DGS does not know are drawn several times side by side.

`dgsAddStyleSheet` also takes the path of a `.css` file. It covers the controls your resource creates, and those of all resources when the second argument is `true`. `borderRadius`, `border`, `backgroundColor` and `backgroundImage` work with `dgsSetProperty` too.

## Coming from DGS 3

Replace the `dgs` folder and restart. A few things differ on purpose:

- Setting the whole text of a memo keeps the caret and the scroll position.
- A control that is disabled or hidden gives up the keyboard focus.
- A scroll pane hides its scroll bars once the content fits.
- The `/dgscmd` console window is not included.

## Updates

DGS looks for a new version on GitHub every two hours and writes a line to the server log when there is one. Nothing is installed until an admin types `/updatedgs`; restart DGS afterwards. Files are checked against their hash and written only after all of them have arrived.

An update keeps the setting values in `meta.xml`, `styleManager/styleMapper.lua`, and the files you list in `meta.xml` between the two `Add Your Styles Here` lines. The settings are in the `Updater` group of the admin panel. `/dgsver` prints the installed version.

To publish a new version, raise the number in `update.cfg`.

## Debugging

`/debugdgs 1` shows memory, frame time and element counts. `/debugdgs 2` adds the element under the cursor: position, size and parents. `/debugdgs 3` also selects disabled elements and shows which line of which file created an element. `/debugdgs 0` turns it off.

## Project layout

| Path | Contents |
|---|---|
| `core/elements/` | the controls, one file each |
| `core/functions/` | properties, renderer, text layout, animation, styles, drag and drop |
| `compat/` | the DGS 3 functions and plugins |
| `plugin/` | newer plugins, such as pasting images |
| `utils/` | Arabic and bidirectional text, CSS values, QR codes |
| `styleManager/` | styles |
| `dgsComponents.xml` | which files run, and in which order |
| `meta.xml` | which files are downloaded |
| `tests/` | simulator, tests and example scenes |

A new file goes into both `dgsComponents.xml` and `meta.xml`. With `wake="functionName"` it is loaded the first time that function is used.

## Tests

The simulator runs DGS without the game, with Lua 5.1 and Python 3:

```sh
lua5.1 tests/test.lua                                       # unit tests
lua5.1 tests/sim/run.lua tests/scenes/readme.lua dgs4 out   # run a scene
python3 tests/sim/render.py out                             # draw it to PNG files
```

## Performance

Lua time compared with DGS 3, measured in the offline simulator. It leaves out the graphics card, so it is not a frame rate.

| Scene | Less Lua time than DGS 3 |
|---|---|
| Buttons | 52.9% |
| Grid list, not moving | 67.4% |
| Grid list, scrolling | 16.0% |
| Chat box | 19.6% |
| Hidden elements | 6.4% |
| Creating elements | 39.4% |

The chat box and creating elements allocate more memory than in DGS 3.

## Links

[DGS wiki](https://wiki.mtasa.com/wiki/Resource:DGS) · [Discord](https://discord.gg/QEs8q6W) · [DGS 3](https://github.com/thisdp/dgs)
