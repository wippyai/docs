---
title: "Terminal I/O"
description: "Read from stdin and write to stdout/stderr for CLI applications."
---

# Terminal I/O
<secondary-label ref="process"/>
<secondary-label ref="io"/>

The `io` module reads from standard input and writes to standard output and standard error in terminal applications.

This is an API reference. Its snippets are isolated calls; a terminal process should propagate returned structured Lua errors when the result affects control flow.

<note>
This module is available only to processes running on a <a href="../../system/terminal.md">Terminal Host</a>, not to regular functions.
</note>

## Loading

```lua
local io = require("io")
```

## Writing to Stdout

Write values to standard output without a trailing newline:

```lua
local ok, err = io.write("text", "more")
```

| Parameter | Type | Description |
|-----------|------|-------------|
| `...` | any | Strings and numbers to concatenate. Use `tostring` explicitly for other display values. |

**Returns:** `boolean, error`

## Print with Newline

Write values to standard output, separated by tabs and followed by a newline:

```lua
local ok, err = io.print("value1", "value2", 123)
if err then return nil, err end
```

| Parameter | Type | Description |
|-----------|------|-------------|
| `...` | any | Variable number of values to print |

**Returns:** `boolean, error`

A missing destination returns `nil` and a structured `errors.UNAVAILABLE` error. A failed write stops output and returns `nil` with `errors.INTERNAL`. Earlier bytes may already be visible.

## Writing to Stderr

Write values to standard error, separated by tabs and followed by a newline:

```lua
local ok, err = io.eprint("Error:", message)
if err then return nil, err end
```

| Parameter | Type | Description |
|-----------|------|-------------|
| `...` | any | Variable number of values to print |

**Returns:** `boolean, error`

A missing destination returns `nil` and a structured `errors.UNAVAILABLE` error. A failed write stops output and returns `nil` with `errors.INTERNAL`. Earlier bytes may already be visible.

## Reading Bytes

Read up to `n` bytes from standard input:

```lua
local data, err = io.read(1024)
```

| Parameter | Type | Description |
|-----------|------|-------------|
| `n` | integer | Number of bytes to read (default: 1024, values <= 0 become 1024) |

**Returns:** `string, error`. A successful read may return fewer than `n` bytes or an empty string. Count bytes, which may split a UTF-8 character. The standard terminal port delivers final bytes before reporting a simultaneous end of input on the next read.

## Reading a Line

Read one line from standard input:

```lua
local line, err = io.readline()
```

**Returns:** `string, error`. The trailing `\n` and `\r` are removed. EOF after partial input returns that partial line; EOF without input returns `nil` and a structured error. A blank line returns the empty string successfully. Subsequent line and byte reads on the same port continue from the remaining input.

## Raw Mode

Enable or disable raw terminal mode, which disables line buffering and echo:

```lua
local ok, err = io.raw(true)
if err then return nil, err end
-- Release this reference on every exit path.
local restored, restore_err = io.raw(false)
if restore_err then return nil, restore_err end
```

| Parameter | Type | Description |
|-----------|------|-------------|
| `enable` | boolean | `true` to enable, `false` to disable (default: `true`) |

**Returns:** `boolean, error`

Raw mode is reference-counted: each `io.raw(true)` call must be matched by an `io.raw(false)` call. The terminal returns to normal mode automatically when the process exits.

## Flushing Output

Flush the standard-output buffer:

```lua
local ok, err = io.flush()
```

**Returns:** `boolean, error`. The call is a successful no-op when standard output does not implement `Sync()`.

## Command Line Arguments

Retrieve the command-line arguments:

```lua
local args = io.args()
```

**Returns:** `string[]`

The standard terminal host supplies string input arguments in order, starting at index 1. `io.args()` returns only the array. It returns an empty table when no terminal context is available.

## Errors

This module returns structured Lua errors. A missing terminal context uses `errors.UNAVAILABLE`; direct write/flush and invalid yield-response failures use `errors.INTERNAL`. Dispatcher-backed read, readline, and raw-mode failures preserve underlying error metadata when available. `io.args()` has no error return.
