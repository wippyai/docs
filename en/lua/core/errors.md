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

`errors.new` accepts either a string message or a table with a string `message` and optional `kind`, `retryable` and `details`. The `(kind, message)` form is not supported.

An error is a value: `return nil, err` reports it to the caller, `error(err)` raises it. Its fields are set in the constructor; the methods below only read them.

## Wrapping Errors

Wrap an error to add context while preserving its kind, retry metadata, and details:

```lua
local data, err = db:query("SELECT * FROM users")
if err then
    return nil, errors.wrap(err, "failed to load users")
end
```

The wrapper keeps the kind, retryability, details and message of the cause. The context appears in the stack:

```lua
local cause = errors.new({message = "missing row", kind = errors.NOT_FOUND})
local err = errors.wrap(cause, "load invoice")
assert(tostring(err) == "missing row")
assert(string.find(err:stack(), "load invoice", 1, true))
assert(errors.is(err, errors.NOT_FOUND))
```

## Error Methods

| Method | Returns | Description |
|--------|---------|-------------|
| `err:kind()` | string | Error category |
| `err:message()` | string | Error message |
| `err:retryable()` | boolean/nil | Whether operation can be retried |
| `err:details()` | table/nil | Structured metadata |
| `err:stack()` | string | Stack trace with the wrapping context |
| `tostring(err)` | string | Error message |

## Checking Kind

Compare with the constants in `errors`; the kind strings differ from the constant names, for example `errors.NOT_FOUND` is `"NotFound"`.

```lua
if errors.is(err, errors.INVALID) then
    -- handle invalid input
end

-- Or compare directly
if err:kind() == errors.NOT_FOUND then
    -- handle missing resource
end
```

`errors.is` returns `false` for values that are not structured errors, such as strings.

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

Use `errors.call_stack` to inspect a structured call stack. It returns `nil` when no frames were captured. Each frame has `level`, `source`, `line`, `name` and `type`:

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

Retryability is separate from the kind. Check `err:retryable()`:

| Result | Meaning |
|--------|---------|
| `true` | A retry may succeed |
| `false` | A retry does not help |
| `nil` | Not specified |

`true` does not make a repeat safe: a write that timed out may already have taken effect.

## Error Details

`details` is a table with string keys; other keys are dropped. `err:details()` returns a copy, or `nil` when there are none.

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
