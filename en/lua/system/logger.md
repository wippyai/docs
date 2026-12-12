---
title: "Logging"
description: "Structured logging with debug, info, warn, and error levels."
---

# Logging
<secondary-label ref="function"/>
<secondary-label ref="process"/>
<secondary-label ref="io"/>

The `logger` module writes structured messages at debug, info, warn, and error levels.

This is an API reference. Each snippet is an isolated logging operation and assumes an execution context with the desired logger configuration.

Log calls return no values. When the execution context provides them, each call also adds the process `pid` and the source `location` derived from the current frame.

## Loading

```lua
local logger = require("logger")
```

## Log Levels

### `logger:debug`

Write a debug-level log message.

```lua
logger:debug("message", {key = "value"})
```

### `logger:info`

Write an info-level log message.

```lua
logger:info("message", {key = "value"})
```

### `logger:warn`

Write a warning-level log message.

```lua
logger:warn("message", {key = "value"})
```

### `logger:error`

Write an error-level log message.

```lua
logger:error("message", {key = "value"})
```

All four log-level methods accept the same parameters:

| Parameter | Type | Description |
|-----------|------|-------------|
| `message` | string | Log message |
| `fields` | table? | Contextual key-value pairs |

Only string keys become field names. Strings, numbers, integers, booleans, errors, and structured Lua values are converted to log fields; non-string keys are ignored.

Omit the fields argument when there are no fields. If supplied, it must be a table. Passing an explicit `nil` or a string as the fields argument raises a Lua argument error.

`logger:error` preserves the supplied table. Strings, numbers and Lua errors under the `error` key use error formatting. A table or boolean under that key retains its structure or type.

```lua
local fields = {error = "invalid row", row = 12}
logger:error("Import failed", fields)
-- The caller can still read fields.error here.
```

Logging a failure leaves control flow to the caller. Return or propagate the application error separately.

## Logger Customization

### `logger:with`

Create a child logger that adds the same fields to every message.

```lua
local function request_logger(request_id)
    return logger:with({request_id = request_id})
end

request_logger("req-123"):info("message")
```

| Parameter | Type | Description |
|-----------|------|-------------|
| `fields` | table | Fields to attach to all logs |

**Returns:** `Logger`

The original logger is unchanged. Child loggers can be chained with additional `with` and `named` calls. They retain their name and fields, but resolve the active execution logger at each write, so a shared child logger uses the current caller's logging context.

### `logger:named`

Create a child logger with a name.

```lua
local named = logger:named("auth")
named:info("message")
```

| Parameter | Type | Description |
|-----------|------|-------------|
| `name` | string | Logger name |

**Returns:** `Logger`

Names compose in order. For example, `logger:named("import"):named("reader")` appends `import.reader` to the active logger name.

`logger:named("")` raises a Lua argument error (`name cannot be empty`) instead of returning an error value. Logging methods return nothing.

See [Error Handling](lua/core/errors.md) for working with errors.
