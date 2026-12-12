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

Check the error before applying a default. A stored `false` can be a successful result. This example defaults an optional flag only when the key is missing.

```lua
local errors = require("errors")
local enabled, err = ctx.get("preview")
if err then
    if err:kind() == errors.NOT_FOUND then return false end
    return nil, err
end
if type(enabled) ~= "boolean" then
    return nil, errors.new({kind = errors.INVALID, message = "preview must be boolean"})
end
return enabled
```

Use a nonempty string key. Validate the result against the application contract. Signed integer values retain their precision when read, including inside supported maps and arrays.

### Get All Values

```lua
local values, err = ctx.all()
```

**Returns:** `table, error`

`ctx.all()` returns an empty table when an execution context is present but has no request values. A missing execution context returns `nil, errors.INTERNAL`.

The returned table is a local copy. Changing it does not update later reads. For diagnostics, select the fields needed by the consumer.

## Passing Values

A function executor overlays supplied fields on inherited request values. Check the result of `with_context` before using the executor. For example, if the caller has a trace ID and a locale, overriding the locale preserves the trace ID in the child call.

```lua
local funcs = require("funcs")
local exec, err = funcs.new():with_context({locale = "fr"})
if err then return nil, err end
return exec:call("app:render", document_id)
```

Here `app:render` and `document_id` are application inputs. A child process can receive launch values from `process.with_context`. For an already running worker, include each request's correlation ID in the message payload. Sending a message does not replace the worker's launch context.

## Errors

| Condition | Kind | Retryable |
|-----------|------|-----------|
| Empty key | `errors.INVALID` | no |
| Key not found | `errors.NOT_FOUND` | no |
| No execution context available | `errors.INTERNAL` | no |

See [Error Handling](lua/core/errors.md) for working with errors.
