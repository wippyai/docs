---
title: "TTY"
description: "Terminal input events, styled output, presentation surfaces, and local virtual viewports."
---

# TTY
<secondary-label ref="process"/>
<secondary-label ref="io"/>

Terminal input events, styled output, presentation surfaces, and local virtual viewports.

<note>
Input controls and presentation surfaces use the terminal port attached to the calling process frame. A process on a <a href="system/terminal.md">Terminal Host</a> owns the physical terminal; a <code>process.lua</code> on a regular <code>process.host</code> owns a virtual terminal when it is spawned with a viewport grant. Without an attached port, input controls report an unavailable terminal. Text measurement, styling and canvas composition work independently of a port.
</note>

## Loading

```lua
local tty = require("tty")
```

## Model

A **Surface** is one process's exclusive presentation lease on its terminal port. It publishes complete row snapshots; the backend owns diffing and terminal recovery. Only one surface may be open on a port at a time.

A **Canvas** is an in-process styled-cell composition buffer. It clips at cell boundaries and never emits terminal control commands of its own.

A **Viewport** is a local, structured terminal boundary that lets one process host another process's surface without sharing byte streams. The shell decides where viewport content appears and translates input into the child's coordinates; the child sees an ordinary terminal port and does not know whether it is full-screen, tiled, tabbed, or hidden.

Producer grants and ordinary viewer handles are local to one runtime node. A process-bound mount can also authorize a viewer on a configured mesh peer.

## Input Loop

Subscribe before starting input. This `process.lua` entry exits on a close request, a closed input channel or a press of the q key. The process owns its subscription for its lifetime.

```lua
local tty = require("tty")

local function main()
    local input, subscribe_err = tty.events()
    if subscribe_err then return nil, subscribe_err end

    local started, start_err = tty.start()
    if start_err then return nil, start_err end

    while true do
        local ev, open = input:receive()
        if not open or not ev then break end
        if ev.type == "close" then break end
        if ev.type == "key" and ev.action == "press" and ev.key == "q" then break end
    end

    local _, stop_err = tty.stop()
    if stop_err then return nil, stop_err end
    return started
end

return {main = main}
```

Call `events()` before `start()` so a consumer is ready when the first events arrive. On a virtual port, `start()` opens viewer-to-producer event delivery and `stop()` closes it: a `Viewport:send()` outside that interval fails instead of silently dropping input. Resize delivery is independent of input state.

## Input Control

### `tty.start()`

Start input delivery for the current port. A physical terminal switches to raw mode.

```lua
local ok, err = tty.start()
```

**Returns:** `boolean, error`

### `tty.stop()`

Stop input delivery and restore the terminal to normal mode.

```lua
local ok, err = tty.stop()
```

**Returns:** `boolean, error`

### `tty.events()`

Subscribe to the port's terminal events and return a channel. Events are delivered as tables with a `type` field. Subscribe once and reuse the channel.

```lua
local events, err = tty.events()
```

**Returns:** `EventChannel, error`

`EventChannel` has `receive()` and `case_receive()`, so it composes with `channel.select`.

### tty.screen_size()

Read the current terminal dimensions.

```lua
local width, height, err = tty.screen_size()
```

**Returns:** `number, number, error`

### `tty.mouse(enable)`

Enable or disable mouse event tracking.

```lua
local ok, err = tty.mouse(true)
```

| Parameter | Type | Description |
|-----------|------|-------------|
| `enable` | boolean | `true` to enable, `false` to disable |

**Returns:** `boolean, error`

## Surface

A surface is the port's presentation lease. Acquire one, publish complete frames, and close it when done.

### tty.surface(options?)

```lua
local surface, err = tty.surface({
    alternate_screen = true,
    hide_cursor = true,
    synchronized_output = true,
})
```

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `alternate_screen` | boolean | false | Present on the terminal's alternate screen buffer |
| `hide_cursor` | boolean | false | Hide the terminal cursor while the surface is open |
| `synchronized_output` | boolean | false | Wrap each frame in synchronized-output markers |

**Returns:** `Surface, error`

Opening a second surface on a port that already has one fails. A virtual port keeps the options as surface metadata; a physical port translates them into terminal modes and restores them on close.

### surface:present(rows, options?)

Publish a complete array of row strings. Row `1` is the top line.

```lua
local stats, err = surface:present(rows, {
    cursor = {x = 12, y = 3, visible = true},
    images = {
        {placement_id = "logo", image = logo, x = 2, y = 2, cols = 20, rows = 8, alt = "Logo"},
    },
})
```

| Parameter | Type | Description |
|-----------|------|-------------|
| `rows` | string[] | Complete frame, at most 16384 rows |
| `options.cursor` | table | `{x, y, visible}` in one-based surface coordinates |
| `options.images` | table[] | Complete retained-image placement set for the frame |

Omitting `cursor` preserves the last explicit cursor state. All three cursor fields are required when `cursor` is present.

**Returns:** `stats, error` — an immutable record with `rows`, `changed_rows`, and `bytes_written`. A physical frame identical to the previous one writes nothing.

### surface:invalidate()

Forget backend presentation state without erasing the logical frame. The next `present` commits even when its rows are unchanged. Use it after an outer terminal resize or when another owner may have disturbed physical state.

**Returns:** `boolean`

### surface:close()

Release the lease. Idempotent: later calls return the first close result. A physical backend restores terminal modes.

**Returns:** `boolean, error`

### surface:capabilities()

Return `{images = "native" | "kitty" | "pending" | "none"}`. Start terminal
input before probing. A physical backend may briefly return `pending` while it
queries the terminal; virtual surfaces retain images without probing.

**Returns:** One immutable table with the `images` field.

### surface:clipboard(text)

Write an OSC 52 clipboard request on a physical surface. Text must be valid
UTF-8 and at most 65,536 bytes. Success means the terminal output accepted the
request; terminal policy may still ignore it. Virtual surfaces return an
unsupported error, and the API provides no clipboard read or acknowledgement.

**Returns:** `boolean, error`

## Retained Images

Import a PNG into bounded runtime storage, then place its handle in a complete
surface frame:

```lua
local image, import_err = tty.image(png_bytes)
if import_err then return nil, import_err end
local info, info_err = image:info()
if info_err then
    image:close()
    return nil, info_err
end

local stats, present_err = surface:present(rows, {images = {{
    placement_id = "preview",
    image = image,
    x = 1, y = 1, cols = 40, rows = 12,
    src = {x = 0, y = 0, width = info.width, height = info.height},
    z = 1,
    alt = "Preview",
}}})
image:close() -- This example submits the image once.
if present_err then return nil, present_err end
return stats
```

`image:info()` returns an immutable record with `id`, `format`, `width`, `height` and `bytes`, or nil and an error. Pass a live handle to `present`. Keep your handle open if you plan to submit the image again.

Omit `src` for the full image. An explicit crop needs positive width and height and must fit within the PNG. Use unique nonempty placement IDs of at most 128 bytes, with up to 256 placements per frame. The optional `alt` accepts up to 256 bytes and `z` is a signed 32-bit integer.

`tty.image()` validates PNG bytes asynchronously. `image:read()` explicitly
exports the encoded bytes and `image:close()` releases the reference. Source
pixel coordinates are zero-based; destination cell coordinates are one-based.
Omitting `images` from a later `present` clears prior placements. Unsupported
physical terminals display the placement's `alt` text, while virtual surfaces
keep the image resource for viewers.

## Canvas

A canvas is a bounded styled-cell buffer used to compose a frame before presenting it.

### tty.canvas(width, height)

```lua
local canvas = tty.canvas(width, height)
```

Width is capped at 16384 columns, height at 16384 rows, and the area at 262,144 cells. Out-of-range arguments raise an argument error.

**Returns:** `Canvas`

Drawing accepts styled text, not terminal commands. SGR colors and OSC 8 links are preserved; erase, cursor-motion, and other control-only output is not emitted. Each placement is clipped independently at cell boundaries with grapheme-width awareness, so a clipped escape sequence cannot leak into neighboring content.

### canvas:clear(fill?)

Clear every cell. An optional styled `fill` string is repeated across each row.

```lua
canvas:clear()
canvas:clear(tty.style():background("#1a1a1a"):render(" "))
```

**Returns:** `boolean`

### canvas:put(x, y, text, width?)

Place one styled row at one-based `x`, `y` and clip it to `width` cells (default: the canvas width). Coordinates may be negative or past the edge; the placement is clipped rather than rejected. A newline ends the row, so use `put_rows` for multi-row content.

```lua
canvas:put(3, 1, tty.style():bold():render("Title"), 40)
```

**Returns:** `boolean`

### canvas:put_rows(x, y, rows, width?)

Place an array of styled rows starting at `x`, `y`, one row per line downward. Every entry is validated before anything is drawn.

```lua
canvas:put_rows(2, 2, child_rows, inner_width)
```

**Returns:** `boolean`

### canvas:rows()

Render the complete row array, ready for `surface:present`.

**Returns:** `string[]`

## Viewport

A viewport is a virtual terminal port. The creating process is its first viewer; the process admitted with its grant is its producer.

### tty.viewport(options?)

```lua
local view, err = tty.viewport({
    width = 80,
    height = 24,
    page = {foreground = "#e0def4", background = "#191724"},
})
```

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `width` | number | 80 | Columns, 1 to 65535 |
| `height` | number | 24 | Rows, 1 to 65535 |
| `page` | table | none | Opaque `#RRGGBB` foreground and background defaults |

The area is capped at 262,144 cells.

**Returns:** `Viewport, error`

### tty.attach(handle)

Attach a viewer with a local handle or redeem a mount in its designated recipient process. An ordinary viewer handle stays local. A mount can be local or remote and carries the rights granted by the issuer.

```lua
local view, err = tty.attach(handle)
```

**Returns:** `Viewport, error`

### viewport:grant()

Return the one-shot producer capability. Pass it as the `terminal` spawn option:

```lua
local grant = assert(view:grant())
local child = assert(process.with_options({terminal = grant})
    :spawn_monitored("app:child", "app:workers"))
```

Admission consumes the grant transactionally: a rejected start restores an unresolved grant, while a process that has resolved the port consumes that grant permanently. While admission is pending or a producer holds the port, `grant()` returns nil and an error. Once the producer retires, the creator can request a fresh grant on the surviving viewport. Closing a surface alone leaves the port attached. A host that does not support terminal attachments rejects the spawn instead of dropping the option. See [Processes](lua/core/process.md#spawner-with-options).

**Returns:** `string, error`

### viewport:handle()

Return the local viewer handle for `tty.attach`. The creating process retains creator authority when it reattaches its own live handle.

**Returns:** A handle string on success, or nil and an error on access failure.

### viewport:snapshot(after_revision?)

Read the current dimensions, rows, cursor, and revision. With `after_revision`, return `nil` when the revision is unchanged.

```lua
-- revision is the integer from the last applied frame.
local frame, err = view:snapshot(revision)
if err then return nil, err end
if frame then
    canvas:put_rows(2, 2, frame.rows, inner_width)
    revision = frame.revision
end
```

**Returns:** A snapshot when the supplied integer differs from the current revision, nil on equality, or nil and an error on access failure. For the first sample call `view:snapshot()` without an argument.

| Field | Type | Description |
|-------|------|-------------|
| `revision` | number | Monotonic revision of this frame |
| `width` | number | Viewport columns |
| `height` | number | Viewport rows |
| `rows` | string[] | Rows last published by the producer |
| `cursor` | table | `{x, y, visible}` in one-based coordinates, absent until the producer publishes explicit cursor state |
| `images` | table[] | Retained image placement metadata |
| `layers` | string[] | Ordered presentation layers |
| `images_omitted` | boolean | Image metadata was omitted, for example when remote peers lack shared graphics support. Even a false value does not pin image bytes. |

A page resolves terminal-default cells and omitted rows to explicit colors. The
creator can change it with `viewport:set_page(page)`; passing `nil` restores the
producer's original rows. Page changes advance the revision without requiring
the producer to repaint. Reapplying the same colors with different hex letter case leaves the revision unchanged.

### viewport:updates()

Return a channel of coalesced revision watermarks. `receive()` yields a revision and true while open, or nil and false on closure. `case_receive()` composes with `channel.select`.

```lua
local updates = assert(view:updates())
```

Updates are bounded hints, not an event log. Subscribe before reading the initial snapshot. Intermediate revisions can be skipped and a received hint can already be stale. Read `snapshot(last_applied)` and track the revision of the frame actually rendered. Repeated `updates()` calls on one view share the same channel. Check `selected.ok` before using a selected value. Presentation and resize never block on a slow viewer.

**Returns:** `ViewportUpdateChannel, error`

### viewport:send(event)

Forward a validated event record to the producer. For ordinary input, the producer must have called `tty.start()`. Use `resize` for geometry changes.

```lua
assert(view:send(event))
assert(view:send({type = "close"}))
```

**Returns:** `boolean, error`

### viewport:resize(width, height)

Update the viewport geometry. When the size changes, viewers get a new revision. You can resize before a producer attaches. The local broker also sends a `resize` event to an attached producer, even if the dimensions are unchanged.

**Returns:** `boolean, error`

### viewport:close()

Detach this viewer only. Closing the last viewer does not kill a live producer, and closing the producer's port does not destroy state while viewers remain.

**Returns:** `boolean, error`

### viewport:mount(recipient_pid, rights)

Issue a process-bound reference for a local or remote viewer. Rights are
independent and default to false:

```lua
local observation = assert(view:mount(agent_pid, {observe = true}))
local control = assert(view:mount(agent_pid, {input = true, resize = true}))

-- In the exact recipient process, on this node or an authenticated mesh peer:
local observer = assert(tty.attach(observation))
local controller = assert(tty.attach(control))
```

Request at least one right. The creator needs `tty.mount` and permission for each requested action (`tty.observe`, `tty.input`, `tty.resize`) on the viewport handle. An input-only mount cannot take a snapshot. A resize-only mount can call `resize` directly.

A mount is bound to the recipient's full PID and can be redeemed only once.
Mounted viewers cannot create producer grants or delegate further mounts.
Remote mounts use a renewable lease; reconnecting requires a fresh mount and
cannot replay terminal input. Use `viewport:revoke(reference)` to revoke an
issued mount. Closing the owner viewport or ending the owner process revokes
its mounts.

### viewport:capture()

Atomically pin a viewport revision and its retained image resources:

```lua
local capture, err = view:capture()
if err then return nil, err end
local snapshot = capture:snapshot()
local first = snapshot.images[1]
if not first then
    capture:close()
    return nil, "no image in this frame"
end
local image, image_err = capture:image(first.image_id)
capture:close()
if image_err then return nil, image_err end
local data, read_err = image:read()
image:close()
return data, read_err
```

A plain `snapshot()` does not retain image bytes. A capture does until closed;
image handles already acquired from it remain independently owned.

## Event Types

Events are tables with a `type` field that determines which other fields are present. Coordinates are one-based. The same records are accepted by `viewport:send()`.

### Key Event

```lua
{
    type = "key",
    key = "a",           -- printable character or key name
    key_type = "runes",  -- "runes" for printable, or special key name
    action = "press",    -- "press" or "release"
    alt = false,
    ctrl = false,
    shift = false
}
```

### Mouse Event

For physical mouse tracking, call `tty.mouse(true)` after input starts. On a virtual port, mouse events come from the viewer.

```lua
{
    type = "mouse",
    action = "press",    -- "press", "release", "motion", "wheel"
    button = "left",     -- button name
    x = 10,
    y = 5,
    alt = false,
    ctrl = false,
    shift = false
}
```

### Resize Event

```lua
{type = "resize", width = 120, height = 40}
```

### Start Event

The physical input reader emits initial dimensions when its size query succeeds during startup. Use `tty.screen_size()` when the program needs dimensions without waiting for a start event. A virtual input controller can start without sending this event.

```lua
{type = "start", width = 120, height = 40}
```

### Focus Event

Reports keyboard ownership.

```lua
{type = "focus", focused = true}
```

### Visibility Event

Reports whether repainting is useful. It does not prescribe application lifecycle or background computation.

```lua
{type = "visibility", visible = true}
```

### Paste Event

```lua
{type = "paste", text = "pasted content"}
```

### Close Event

Asks the producer to shut down. A shell sends it through `viewport:send` to request a graceful child exit.

```lua
{type = "close"}
```

## Key Bindings

Create reusable key bindings that match against key events:

```lua
local quit = tty.bind({
    keys = {"q", "ctrl+c"},
    help = {key = "q/ctrl+c", desc = "quit"}
})

-- In event loop
if ev.type == "key" and ev.action == "press" and quit:matches(ev) then
    break
end
```

### `tty.bind(config)`

| Field | Type | Description |
|-------|------|-------------|
| `keys` | string[] | Required. Key patterns to match (e.g. `"a"`, `"ctrl+c"`, `"enter"`) |
| `help` | table | Optional. `{key = "...", desc = "..."}` for help text |

**Returns:** `KeyBinding`

The type schema requires `keys`. At runtime, an omitted or empty `keys` table creates a binding that never matches.

A binding checks both press and release events. Filter on `action` to run a command once per press. Modifier prefixes follow the order `ctrl+alt+shift+`. For example, a rune event with key `"q"` and both Ctrl and Alt set matches `"ctrl+alt+q"`.

A plain binding can also match the raw `key` or `key_type` even with modifiers held. If only unmodified q should quit, check that `ev.ctrl`, `ev.alt` and `ev.shift` are all false before dispatch. Help text is for display only.

### KeyBinding Methods

| Method | Returns | Description |
|--------|---------|-------------|
| `matches(event)` | boolean | Test if a key event matches this binding |
| `set_enabled(bool)` | self | Enable or disable the binding |
| `is_enabled()` | boolean | Check if the binding is enabled |
| `help()` | table | Returns `{key, desc}` help info |

## Styles

Create styled terminal output. Style values are immutable, so each style method returns a new value.

```lua
local tty = require("tty")
local io = require("io")

local title = tty.style()
    :bold()
    :foreground("#FF0000")
    :padding(0, 1)

local box = tty.style()
    :border(tty.borders.ROUNDED)
    :border_foreground("#00FF00")
    :width(40)
    :padding(1, 2)

local _, print_err = io.print(box:render(title:render("Hello"), "World"))
if print_err then return nil, print_err end
```

### `tty.style()`

Create an empty style.

**Returns:** `Style`

### Style Methods

Setters and `copy()` return a new `Style`. Keep the returned value. `render(...)` joins its string arguments with spaces and returns a string.

#### Text Decoration

| Method | Parameter | Description |
|--------|-----------|-------------|
| `foreground(color)` | string | Text color as `"#RGB"`, `"#RRGGBB"` or a palette index string from `"0"` to `"255"`. Unknown values, including color names, select the terminal default. |
| `background(color)` | string | Background color |
| `bold(enable?)` | boolean | Bold text (default: true) |
| `italic(enable?)` | boolean | Italic text |
| `underline(enable?)` | boolean | Underline text |
| `strikethrough(enable?)` | boolean | Strikethrough text |
| `faint(enable?)` | boolean | Dimmed text |
| `blink(enable?)` | boolean | Blinking text |
| `reverse(enable?)` | boolean | Swap foreground/background |

#### Layout

| Method | Parameter | Description |
|--------|-----------|-------------|
| `width(n)` | integer | Wrap and align within this width including padding, before border and margin |
| `height(n)` | integer | Minimum height including padding, before border and margin |
| `max_width(n)` | integer | Truncate each final line, including border and margin, to this many cells |
| `max_height(n)` | integer | Keep this many lines from the top of the final output |
| `padding(...)` | numbers | Padding (CSS-style: top, right, bottom, left) |
| `margin(...)` | numbers | Margin (CSS-style) |
| `align(pos)` | number | Horizontal alignment |
| `align_vertical(pos)` | number | Vertical alignment |
| `inline(enable?)` | boolean | Remove input line breaks and skip wrapping, padding, borders and margins. An explicit height can still add rows. |

#### Borders

| Method | Parameter | Description |
|--------|-----------|-------------|
| `border(name, ...)` | string, booleans | Border style, optional per-side toggles |
| `border_foreground(...)` | strings | Border color(s) |
| `border_background(...)` | strings | Border background color(s) |

#### Other

| Method | Description |
|--------|-------------|
| `render(...)` | Render strings with this style applied |
| `copy()` | Create a copy of this style |

Spacing and border options accept one value for all sides, two for vertical and horizontal, three for top, horizontal and bottom, or four for top, right, bottom and left. With no side flags, `border` draws all sides. A hidden border reserves space.

### Border Constants

```lua
tty.borders.NORMAL
tty.borders.ROUNDED
tty.borders.THICK
tty.borders.DOUBLE
tty.borders.HIDDEN
```

### Alignment Constants

```lua
tty.align.LEFT    -- 0
tty.align.CENTER  -- 0.5
tty.align.RIGHT   -- 1
```

## Text Utilities

The `tty.text` subtable provides layout and measurement functions for styled text.

### Measurement

```lua
local w = tty.text.width("hello")         -- printable width (ANSI-aware)
local h = tty.text.height("a\nb\nc")      -- line count
local w, h = tty.text.size("hello\nworld") -- both
```

### Clipping

```lua
-- Truncate to a printable width, with an optional tail
local head = tty.text.truncate(line, 40)
local head = tty.text.truncate(line, 40, "…")

-- Take the printable cell range [left, right)
local middle = tty.text.cut(line, 10, 30)
```

Both preserve ANSI state and grapheme boundaries, so styled text can be clipped and spliced without breaking escape sequences. `truncate` returns an empty string for a width of zero or less; `cut` returns an empty string when `right` is not greater than `left`.

Use `tty.text.plain(s)` to extract text without terminal formatting. It keeps tabs and line feeds and strips other control characters. For a selection, cut the styled row first, then extract the plain text. Cell offsets in `cut` start at zero. A grapheme that crosses a cut boundary is omitted. The tail in `truncate` counts toward the cell budget.

### Joining

```lua
-- Join side by side, aligned at top
local row = tty.text.join_horizontal(tty.text.position.TOP, left, right)

-- Stack vertically, centered
local col = tty.text.join_vertical(tty.text.position.CENTER, top, bottom)
```

### Max Dimensions

```lua
local w = tty.text.max_width({"short", "a longer string"})   -- widest
local h = tty.text.max_height({"one\ntwo", "single"})         -- tallest
```

### Placement

Place a string within a box with the given dimensions:

```lua
-- Center in a 80x24 box
local out = tty.text.place(80, 24, tty.text.position.CENTER, tty.text.position.CENTER, content)

-- Horizontal only
local out = tty.text.place_horizontal(80, tty.text.position.RIGHT, content)

-- Vertical only
local out = tty.text.place_vertical(24, tty.text.position.BOTTOM, content)
```

### Position Constants

```lua
tty.text.position.TOP      -- 0
tty.text.position.LEFT     -- 0
tty.text.position.CENTER   -- 0.5
tty.text.position.BOTTOM   -- 1
tty.text.position.RIGHT    -- 1
```

## Permissions

Access to a physical terminal comes from the process frame. Attaching a
producer with `process.with_options({terminal = grant})` requires
`process.context` on the spawning side. Delegated viewports additionally check:

| Action | Resource | Description |
|--------|----------|-------------|
| `tty.mount` | Owner viewport handle | Issue a process-bound mount |
| `tty.observe` | Owner viewport handle | Read snapshots, updates, and captures |
| `tty.input` | Owner viewport handle | Forward input events |
| `tty.resize` | Owner viewport handle | Resize the viewport |

## See Also

- [Terminal UI](tutorials/tty.md) — build a shell that hosts a child in a viewport
- [Terminal I/O](lua/system/io.md) — stdin/stdout/stderr operations
- [Terminal Host](system/terminal.md) — Terminal host configuration
- [Command Execution](lua/dynamic/exec.md) — PTY processes and terminal sessions
- [Processes](lua/core/process.md) — spawn options, monitoring, lifecycle events
