---
title: "Request Context"
description: "Access request-scoped context values. Context is set via Funcs or Process."
---

# Request Context
<secondary-label ref="function"/>
<secondary-label ref="process"/>
<secondary-label ref="workflow"/>

The `ctx` module reads request-scoped values propagated through [function calls](lua/core/funcs.md) or [process operations](lua/core/process.md). This page is an API reference; the snippets show individual calls inside an executable Lua entry.

## Loading

```lua
local ctx = require("ctx")
```

## Context Access

### Get a Value

```lua
local value, err = ctx.get("key")
```

| Parameter | Type | Description |
|-----------|------|-------------|
| `key` | string | Context key |

**Returns:** `any, error`

A stored `false` is a valid result, so check the error before applying a default:

```lua
local errors = require("errors")
local enabled, err = ctx.get("preview")
if err then
    if err:kind() == errors.NOT_FOUND then return false end
    return nil, err
end
return enabled
```

### Get All Values

```lua
local values, err = ctx.all()
```

**Returns:** `table, error`

`ctx.all()` returns an empty table when an execution context is present but has no request values. A missing execution context returns `nil, errors.INTERNAL`.

The returned table is a local copy. Changing it does not update later reads.

## Passing Values

`funcs` executors and `process.with_context` pass values to the called function or child process. They are laid over the inherited values, so keys that are not overridden are kept:

```lua
local funcs = require("funcs")
local exec, err = funcs.new():with_context({locale = "fr"})
if err then return nil, err end
return exec:call("app:render", document_id)
```

To give a running process a new value, put it in the message payload.

## Errors

| Condition | Kind | Retryable |
|-----------|------|-----------|
| Empty key | `errors.INVALID` | no |
| Key not found | `errors.NOT_FOUND` | no |
| No execution context available | `errors.INTERNAL` | no |

See [Error Handling](lua/core/errors.md) for working with errors.
