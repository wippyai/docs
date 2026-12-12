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

`errors.new` accepts either a string message or a table with a required string `message` field. Supply `kind` as an error constant, `retryable` as a boolean and `details` as a table with string keys. These three fields are optional. The `(kind, message)` form is unsupported. The first string can become the message, leaving the kind unspecified.

The methods below read existing fields. Set metadata in the constructor. Creating an error returns a value. For an operation with a result and error pair, use `return nil, err` to report failure. Calling `error(err)` raises the value and changes how the caller must handle it.

## Wrapping Errors

Wrap an error to add context while preserving its kind, retry metadata, and details:

```lua
local data, err = db:query("SELECT * FROM users")
if err then
    return nil, errors.wrap(err, "failed to load users")
end
```

The first argument supplies the cause. A string cause has no structured classification to preserve. The second argument supplies context. If it is an error object, the wrapper uses its message for context. For an error created with `errors.new("missing row")` and wrapped with `"load profile"`, both `wrapped:message()` and `tostring(wrapped)` return `"missing row"`. Inspect `wrapped:stack()` for the context.

A subsequent wrapper can include earlier context in its message. Choose public response fields explicitly and keep internal diagnostics separate. Avoid routing errors by parsing message text.

## Error Methods

| Method | Returns | Description |
|--------|---------|-------------|
| `err:kind()` | string | Error category |
| `err:message()` | string | Error message |
| `err:retryable()` | boolean/nil | Whether operation can be retried |
| `err:details()` | table/nil | Structured metadata |
| `err:stack()` | string | Formatted diagnostic stack with wrapping context |
| `tostring(err)` | string | Message text |

## Checking Kind

```lua
if errors.is(err, errors.INVALID) then
    -- handle invalid input
end

-- Or compare directly
if err:kind() == errors.NOT_FOUND then
    -- handle missing resource
end
```

Use the constants directly. For example, the value of `errors.NOT_FOUND` is `"NotFound"`. A string containing the message or a plain table with a `kind` field fails the structured `errors.is` check. A negative result for one kind leaves other kinds possible.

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

Use `errors.call_stack(err)` to inspect the Lua frames captured for this error. It returns `nil` when no frames are available or the value is not a structured error. Each frame has `level`, `source`, `line`, `name` and `type` fields. Keep internal stack data out of public responses.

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

Check `err:retryable()` explicitly. A value of `false` advises against another attempt. A value of `nil` leaves the decision unspecified. A value of `true` makes the operation a candidate for retry.

Before repeating an operation, check cancellation, the remaining deadline and the attempt budget. A timed-out write may already have committed. Check its outcome or use the operation’s documented idempotency guarantee before trying again.

## Error Details

`err:details()` returns `nil` when no entries are present. Store a list under a named key and use consecutive indices starting at one. Sparse and mixed-key tables can lose numeric entries during conversion. Reading the details gives you a copy.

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
