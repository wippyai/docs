---
title: "Channels and Coroutines"
description: "Go-style channels for inter-coroutine communication. Coordinate local workers with buffered or unbuffered channels, select cases, and explicit stream closure."
---

# Channels and Coroutines
<secondary-label ref="function"/>
<secondary-label ref="process"/>
<secondary-label ref="workflow"/>

Channels exchange values between concurrent tasks. They can be buffered or unbuffered and can be combined with `channel.select` to coordinate multiple operations.

This is an API reference. The basic blocks are isolated snippets; the timeout and non-blocking sections use application-provided values. The fan-in example defines a helper that accepts input channels and a callback. The worker-pool block is a complete in-process example.

The `channel` and `coroutine` globals are always available. Channels coordinate coroutines within one Lua process; use process messaging, functions, or queues across process boundaries.

## Creating Channels

An unbuffered channel (size 0) requires a sender and receiver to be ready before a transfer completes. A buffered channel allows sends to complete while buffer space is available.

```lua
-- Unbuffered: synchronizes sender and receiver
local sync_ch = channel.new()

-- Buffered: queue up to 10 messages
local work_queue = channel.new(10)
```

| Parameter | Type | Description |
|-----------|------|-------------|
| `size` | integer | Buffer capacity (default: 0 for unbuffered) |

**Returns:** `channel`

Omitting the capacity or passing `nil` selects zero. A negative, fractional, nonfinite or unrepresentable capacity raises an argument error. A buffer bounds queued items. Limit producer concurrency separately to bound the work retained by blocked senders.

## Sending Values

Sending blocks until a receiver is ready on an unbuffered channel or until buffer space is available on a buffered channel.

```lua
-- Send work to a worker pool
local tasks = {"task-a", "task-b"}
local jobs = channel.new(100)
for i, task in ipairs(tasks) do
    jobs:send(task)  -- Blocks if buffer full
end
jobs:close()  -- Signal no more work
```

| Parameter | Type | Description |
|-----------|------|-------------|
| `value` | any | Value to send |

A successful send returns `true` once the channel accepts the value. Use a separate acknowledgment when you need to know the work completed. Tables retain their identity within the process. Hand off ownership or copy mutable fields before reusing a record.

A direct send to an already closed channel raises. A sender that was blocked when the channel closed resumes with `nil, err`. Arrange for a single owner to close the output after producers finish.

## Receiving Values

Receiving blocks until a value is available or the channel is closed.

```lua
-- Worker consuming from job queue
while true do
    local job, ok = jobs:receive()
    if not ok then
        break  -- Channel closed, no more work
    end
    process(job)
end
```

Here, `jobs` is the application-provided queue and `process` is its task-processing callback.

**Returns:** `any, boolean`

- `value, true` — a value was received
- `nil, false` — the channel is closed and empty

A received `false` or `nil` can be a valid payload. Check the second result to distinguish `nil, true` from `nil, false`.

## Closing Channels

Buffered values remain readable in order after close. Waiting receivers on an empty channel wake with `nil, false`. Closing an already closed channel is a no-op in Lua. Report producer failures separately when readers need to distinguish successful completion from a partial stream.

```lua
local results = channel.new(10)

-- Producer fills results
for _, item in ipairs(data) do
    results:send(process(item))
end
results:close()  -- Signal completion
```

This isolated producer snippet assumes `data` and the `process` callback are provided by the application.

## Selecting from Multiple Channels

`channel.select` waits on multiple channel operations at the same time. It can coordinate event sources, timeouts, and non-blocking checks.

```lua
local result = channel.select(cases, true)  -- use a default if no case is ready
```

| Parameter | Type | Description |
|-----------|------|-------------|
| `cases` | table | Table of case descriptors |
| `default` | boolean | Optional second argument. A true value here or in `cases.default` enables fallback |

**Returns:** `table`

- For a channel case: `{channel, value, ok}` — `channel` is the case's channel, `value` is the received/sent value, `ok` is false for a drained closed receive or a send rejected by closure. In both cases `value` is nil.
- For the default branch (when no case is ready and `default = true`): `{default = true, ok = true}`.

Check `r.default` first, then `r.channel` and `r.ok`. A closed case is ready even with a default. A successful send case returns the accepted payload in `r.value`. A default performs no transfer. Retain the item if it must be retried.

### Timeout Pattern

Use `time.after()` to add a timeout to a channel wait.

```lua
local time = require("time")

local result_ch = application_response_channel
local timeout, err = time.after("5s")
if err then
    return nil, err
end

local r = channel.select {
    result_ch:case_receive(),
    timeout:case_receive()
}

if not r.ok then
    return nil, errors.new("Input closed")
end
if r.channel == timeout then
    return nil, errors.new({ kind = errors.TIMEOUT, message = "Operation timed out" })
end
return r.value
```

This partial pattern assumes the entry lists `time` in `modules:` and the application supplies `application_response_channel`. `time.after` returns one channel on success; invalid or non-positive durations return `nil, error`.

### Fan-in Pattern

Retire only the input that closed. This helper takes two distinct channels. The callback receives the source channel and the original value, including `false` or `nil`.

```lua
local function drain(left, right, consume)
    local active = {left, right}
    while #active > 0 do
        local cases = {}
        for i, ch in ipairs(active) do
            cases[i] = ch:case_receive()
        end
        local r = channel.select(cases)
        if r.ok then
            consume(r.channel, r.value)
        else
            for i, ch in ipairs(active) do
                if r.channel == ch then
                    table.remove(active, i)
                    break
                end
            end
        end
    end
end
```

If several inputs remain continuously ready, use an explicit service policy such as rotating the first case. Selection alone provides no fairness guarantee.

### Non-Blocking Check

Use a default case to check for available data without blocking.

In this isolated pattern, `ch` and the `process` callback come from the application.

```lua
local r = channel.select {
    ch:case_receive(),
    default = true
}

if r.default then
    -- Nothing available, do something else
elseif not r.ok then
    -- The channel is closed
else
    process(r.value)
end
```

## Creating Select Cases

Create send and receive cases for `channel.select`:

```lua
-- Send case - completes when channel can accept value
ch:case_send(value)

-- Receive case - completes when value available
ch:case_receive()
```

Creating a case describes an operation. It performs no transfer. Arguments to `case_send` are evaluated immediately. A send and a receive in the same select cannot satisfy each other. The result does not identify a case index or direction, so use distinct handles when the direction matters.

Non-case entries are ignored. The key `default` is reserved. With no valid case and no default, the call raises an argument error. Losing a case ends that wait only. A separate sender may still need a cancellation path.

## Worker Pool Pattern

```lua
local items = {1, 2, 3, 4}
local num_workers = 2

local function process_item(item)
    return item * 2
end

local work = channel.new(#items)
local results = channel.new(#items)

-- Spawn workers
for _ = 1, num_workers do
    coroutine.spawn(function()
        while true do
            local item, ok = work:receive()
            if not ok then
                return
            end
            results:send(process_item(item))
        end
    end)
end

-- Feed work
for _, item in ipairs(items) do
    work:send(item)
end
work:close()

-- Collect results
local processed = {}
while #processed < #items do
    local result, ok = results:receive()
    if not ok then break end
    table.insert(processed, result)
end
```

After the loop, `processed` contains `2`, `4`, `6`, and `8`; result order depends on coroutine scheduling. The workers share channels because they are coroutines in the same Lua process. This example assumes exactly one numeric result per item and enough buffer space for the entire batch. For small buffers, feed work in a separate coroutine while draining results. For fallible jobs, send a keyed outcome for each accepted job and track worker exits separately. Only a coordinator that knows all senders are finished should close the result stream.

## Errors

| Condition | Kind | Retryable |
|-----------|------|-----------|
| Direct send to an already closed channel | runtime error | no |
| Invalid buffer capacity | argument error | no |
| No valid select case or default | argument error | no |
| `cases` argument to select is not a table | runtime error | no |

## See Also

- [Process Management](lua/core/process.md) - Process spawning and communication
- [Message Queue](lua/storage/queue.md) - Queue-based messaging
- [Functions](lua/core/funcs.md) - Function invocation
