---
title: "Errors"
description: "Structured error handling with categorization and retry metadata. Global errors table available without require."
---

# Errors
<secondary-label ref="function"/>
<secondary-label ref="process"/>
<secondary-label ref="workflow"/>

The global `errors` table creates and inspects structured errors with categories, details, and retry metadata. It is available without `require`.

This is an API reference. Each code block is an isolated snippet, not a complete entry. Variables such as `err` refer to an error returned or created by surrounding application code; the wrapping example assumes `db` is an application-provided database client.

## Creating Errors

```lua
-- Simple message (kind defaults to UNKNOWN)
local err = errors.new("something went wrong")

-- With kind, retryable, and details
local err = errors.new({
    message = "user not found",
    kind = errors.NOT_FOUND,
    retryable = false,
    details = {user_id = 123}
})
```

`errors.new` accepts either a string message or a table with at least a `message` field. The `(kind, message)` form is not supported.

## Wrapping Errors

Wrap an error to add context while preserving its kind, retry metadata, and details:

```lua
local data, err = db:query("SELECT * FROM users")
if err then
    return nil, errors.wrap(err, "failed to load users")
end
```

## Error Methods

| Method | Returns | Description |
|--------|---------|-------------|
| `err:kind()` | string | Error category |
| `err:message()` | string | Error message |
| `err:retryable()` | boolean/nil | Whether operation can be retried |
| `err:details()` | table/nil | Structured metadata |
| `err:stack()` | string | Lua stack trace |
| `tostring(err)` | string | Message text. Use `err:stack()` for wrapping context. |

Wrapping retains the cause and adds context to the diagnostic stack. For a single wrap of a newly created error, the message remains the original text.

```lua
local cause = errors.new({message = "missing row", kind = errors.NOT_FOUND})
local err = errors.wrap(cause, "load invoice")
assert(tostring(err) == "missing row")
assert(string.find(err:stack(), "load invoice", 1, true))
assert(errors.is(err, errors.NOT_FOUND))
```

## Checking Kind

Compare kinds with the constants in `errors`. Their Lua field names can differ from the strings returned by `err:kind()`.

```lua
if errors.is(err, errors.INVALID) then
    -- handle invalid input
end

-- Or compare directly
if err:kind() == errors.NOT_FOUND then
    -- handle missing resource
end
```

## Error Kinds

| Constant | Use Case |
|----------|----------|
| `errors.NOT_FOUND` | Resource doesn't exist |
| `errors.ALREADY_EXISTS` | Resource already exists |
| `errors.INVALID` | Bad input or arguments |
| `errors.PERMISSION_DENIED` | Access denied |
| `errors.UNAVAILABLE` | Service temporarily down |
| `errors.INTERNAL` | Internal error |
| `errors.CANCELED` | Operation was canceled |
| `errors.CONFLICT` | Resource state conflict |
| `errors.TIMEOUT` | Operation timed out |
| `errors.RATE_LIMITED` | Too many requests |
| `errors.UNKNOWN` | Unspecified error |

## Call Stack

Use `errors.call_stack` to inspect a structured call stack:

```lua
local stack = errors.call_stack(err)
if stack then
    print("Thread:", stack.thread)
    for _, frame in ipairs(stack.frames) do
        print(frame.source .. ":" .. frame.line, frame.name)
    end
end
```

## Retryable Errors

Read `err:retryable()` separately from `err:kind()`.

| Result | Meaning |
|--------|---------|
| `false` | The producer advises against retrying. |
| `nil` | The producer supplied no retry advice. Consult the operation's contract. |
| `true` | A retry may succeed. Check whether repeating the operation is safe and whether time and attempts remain. |

A timed-out write may already have taken effect. Before retrying, reconcile the outcome or use the operation's documented idempotency mechanism.

## Error Details

```lua
local err = errors.new({
    message = "validation failed",
    kind = errors.INVALID,
    details = {
        errors = {
            {field = "email", message = "invalid format"},
            {field = "age", message = "must be positive"}
        }
    }
})

local details = err:details()
for _, e in ipairs(details.errors) do
    print(e.field, e.message)
end
```
