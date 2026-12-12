---
title: "Command Execution"
description: "Execute external commands and shell scripts with full control over I/O streams."
---

# Command Execution
<secondary-label ref="function"/>
<secondary-label ref="process"/>
<secondary-label ref="io"/>
<secondary-label ref="permissions"/>

Execute external commands and shell scripts with full control over I/O streams.

For executor configuration, see [Executor](system/exec.md).

## Loading

```lua
local exec = require("exec")
```

## Acquiring an Executor

Get a process executor resource by ID:

```lua
local executor, err = exec.get("app:exec")
if err then
    return nil, err
end

-- Release the executor after processing its jobs.
local _, release_err = executor:release()
if release_err then return nil, release_err end
```

| Parameter | Type | Description |
|-----------|------|-------------|
| `id` | string | Resource ID |

**Returns:** `Executor, error`

## Creating a Process

Create a new process with the specified command:

```lua
-- Simple command
local proc, err = executor:exec("echo 'Hello, World!'")

-- With working directory
local proc = executor:exec("npm install", {
    work_dir = "/app/project"
})

-- With environment variables
local proc = executor:exec("python script.py", {
    work_dir = "/scripts",
    env = {
        PYTHONPATH = "/app/lib",
        DEBUG = "true",
        REPORT_FORMAT = "text"
    }
})

-- Run shell script
local proc = executor:exec("./deploy.sh production", {
    work_dir = "/app/scripts",
    env = {
        DEPLOY_ENV = "production"
    }
})
```

| Parameter | Type | Description |
|-----------|------|-------------|
| `cmd` | string | Executable and literal arguments |
| `options.work_dir` | string | Working directory |
| `options.env` | table | Environment variables |
| `options.pty` | table | Allocate a pseudo-terminal for the child |
| `options.process_group` | boolean | Start the child in its own process group so signals also reach descendants; unsupported on Windows and confined native launches |
| `options.mounts` | table[] | Docker bind mounts: `{source, target, read_only?}`; requires `exec.mount` on each source |
| `options.confine` | table | Narrow the native executor's configured confinement limits |

**Returns:** `Process, error`

The process is created but not started. The creation snippets above are independent examples. Check the creation error before using each handle and either start it or close it. Releasing the executor is separate from closing a process.

Mount sources must be clean absolute paths on the Docker daemon's host; targets must be absolute container paths. Duplicate targets are rejected. Native execution does not support these mounts. Mount authorization checks the supplied source path and does not resolve symlinks.

`confine` may narrow `fs.read`, `fs.write`, `fs.exec`, `env.allow`, `network` (`"none"`), `limits` (`mem_mb`, `pids`, `wall_s`), and `tree.kill_on_owner_exit`. Omitted fields inherit the entry's limits; empty lists deny that class. It cannot add authority, raise limits, or set entry-only `work_dir_roots`, `home`, or `env.set`. See [Native Confinement](system/exec.md#native-confinement).

### Command Parsing

`cmd` is split into an executable and literal arguments using shell-like quoting: single and double quotes group a word, and a backslash escapes the following character. There is no shell, so no variable expansion, globbing, pipes, or redirection happens. An unclosed quote returns `errors.INVALID`.

```lua
-- One argument containing a space, passed literally
local proc = executor:exec("grep 'hello world' notes.txt")

-- $HOME is passed as the five characters $HOME, not expanded
local proc = executor:exec("echo $HOME")
```

To use shell features, invoke a shell explicitly:

```lua
local proc = executor:exec("/bin/sh -c 'ls *.log | wc -l'")
```

### PTY Options

Allocating a PTY gives the child a real terminal: line editing, job control, and full-screen programs work as they do in a shell.

```lua
local proc = executor:exec("/bin/bash --noprofile --norc", {
    pty = {width = 100, height = 30, term = "xterm-256color"},
})
```

| Field | Type | Default | Description |
|-------|------|---------|-------------|
| `width` | number | 80 | Initial PTY columns, 1 to 65535 |
| `height` | number | 24 | Initial PTY rows, 1 to 65535 |
| `term` | string | none | Child `TERM` value |

Omitted or zero initial dimensions use the defaults above for a standalone PTY. The terminal constructor takes missing dimensions from the current screen. Width times height may not exceed 262,144 cells. A PTY-backed process merges the child's output into a single terminal stream. To present it on the caller's terminal and forward input, use [terminal](#terminal).

## start / wait

Start the process once. A failed start closes the handle. A new attempt needs a new process. For a job with no output to drain, wait for completion as follows.

```lua
local proc, create_err = executor:exec("./build.sh")
if create_err then return nil, create_err end

local ok, err = proc:start()
if err then
    return nil, err
end

local exit_code, err = proc:wait()
if err then
    return nil, err
end

if exit_code ~= 0 then
    return nil, errors.new({ kind = errors.INTERNAL, message = "Build failed with exit code: " .. exit_code })
end
```

A successful `wait()` returns a numeric exit code and `nil`. Check the error first, then interpret the code. Calling `wait()` consumes the process handle. Use [done](#done) if you need to continue interacting with the child while observing exit.

## pid

After a successful start and before consuming the handle, `proc:pid()` returns the host process ID and `nil` when the backend provides one. A backend without host identity returns `nil, errors.UNAVAILABLE`. Calling before start or on a closed handle returns `nil, errors.INVALID`. Use a separate application ID for durable job tracking.

## stdout_stream / stderr_stream

Acquire the required streams before starting the child. Check each acquisition error. The caller owns the final drain and close of each acquired stream. Repeated acquisition of the same stream shares the reader.

If both pipes may receive substantial output, drain them concurrently. Reading stdout to EOF before touching stderr can stall a child waiting for space on stderr. Use one reader per stream and bound the amount of output retained. The following helper forwards one stream to an application callback that returns a value and an optional error. The owner closes the stream on every exit.

```lua
local function drain(stream, consume)
    while true do
        local chunk, read_err = stream:read(4096)
        if read_err then return nil, read_err end
        if chunk == nil then return true, nil end
        local _, consume_err = consume(chunk)
        if consume_err then return nil, consume_err end
    end
end
```

On a reader failure, coordinate cancellation and cleanup with the other reader. Track child exit separately from EOF. Another writer can keep a pipe open after the child exits. A PTY merges output into a single terminal stream.

## write_stdin

Write data to process stdin.

```lua
local proc = executor:exec("head -n 3")
local stdout = proc:stdout_stream()

proc:start()

proc:write_stdin("banana\napple\ncherry\n")

local lines = stdout:read()

proc:wait()
stdout:close()
```

Each call writes the given bytes and returns. Call `close_stdin()` when the child
must see EOF:

```lua
local proc = assert(executor:exec("sort"))
local stdout = assert(proc:stdout_stream())
assert(proc:start())
assert(proc:write_stdin("banana\napple\n"))
assert(proc:close_stdin())
local sorted = assert(stdout:read())
```

`close_stdin()` is idempotent. Later writes fail because the input side is
closed. PTY-backed processes do not expose this pipe operation.

## done

Use `done()` to observe exit without consuming the process handle:

```lua
local proc = assert(executor:exec("./worker"))
assert(proc:start())
local exits = assert(proc:done())

local status, open = exits:receive()
if open then
    print(status.code, status.signal, status.error)
end
```

The returned channel delivers one exit record and then closes. Repeated calls
return the same channel. The record contains `code`, optional `signal`, and an
`error` only when the runtime could not observe the exit. A signal exit uses
`128 + signal` as its code. Unlike `wait()`, `done()` leaves the handle usable,
so streams, `signal()`, and `close()` remain available. `wait()` after delivery
returns the recorded code.

## signal / close

Choose one operation for the current state of the handle.

| Operation | Effect |
|-----------|--------|
| `proc:signal(sig)` | Request a signal on a started child and retain the handle. Check the returned error. |
| `proc:close()` | Request ordinary cleanup and give up the handle. |
| `proc:close(true)` | Request forced cleanup and give up the handle. |

`close(force?)` signals a started child with `SIGTERM`, or `SIGKILL` when `force` is true, then reaps it in the background so the call does not block. A child still running after a grace period is killed so the reap always completes. An unstarted handle is simply invalidated, and closing twice is not an error. When `process_group` is enabled, signals target the group and still reach descendants after the leader exits.

Streams acquired before reaping remain readable until their last writer closes,
including a descendant that inherited the pipe. After `close()`, process methods
report `process closed`; use `done()` when the exit matters and the handle must
remain usable.

## resize

Resize the PTY of a PTY-backed process. A pipe-backed process returns an error.

```lua
local ok, err = proc:resize(120, 40)
```

| Parameter | Type | Description |
|-----------|------|-------------|
| `width` | number | Columns, 1 to 65535 |
| `height` | number | Rows, 1 to 65535 |

**Returns:** `boolean, error`

For a `TerminalProcess`, send a `resize` event instead.

## terminal

`executor:terminal(cmd, options?)` creates and starts a PTY process in the caller's current terminal. It returns `TerminalProcess, error` after startup and terminal setup succeed. It accepts the same options and command and mount permissions as `exec()`, and allocates the PTY automatically. This example assumes a configured report-viewer application and exclusive ownership of TTY input for the duration of the call.

```lua
local exec = require("exec")
local tty = require("tty")
local channel = require("channel")

local executor, get_err = exec.get("app:exec")
if get_err then return nil, get_err end
local terminal, launch_err = executor:terminal("report-viewer", {
    pty = {term = "xterm-256color"},
})
if launch_err then
    executor:release()
    return nil, launch_err
end
local done = terminal:done()
local completion, send_err
local events, input_err = tty.events()
if not input_err then
    local _, start_err = tty.start()
    input_err = start_err
end

while not input_err do
    local selected = channel.select({
        events:case_receive(),
        done:case_receive(),
    })
    if selected.channel == done then
        if selected.ok then completion = selected.value end
        break
    end
    if not selected.ok then break end
    if selected.value.type == "close" then break end
    local ok, err = terminal:send(selected.value)
    if not ok then
        send_err = err
        break
    end
end

if not input_err then
    local _, stop_err = tty.stop()
    input_err = stop_err
end
terminal:close()
-- If completion was not already selected, wait for terminal finalization.
if not completion then
    local result, open = done:receive()
    if open then completion = result end
end
executor:release()
if input_err then return nil, input_err end
if send_err then return nil, send_err end
if not completion then return nil, errors.new("Missing terminal completion") end
if completion.terminal_error then return nil, completion.terminal_error end
if not completion.exit then return nil, errors.new("Missing exit record") end
if completion.exit.error then return nil, completion.exit.error end
return completion.exit.code
```

The handle owns PTY emulation, input encoding, resize, termination, and reaping. It needs a terminal port — a [terminal host](system/terminal.md) process, or a process spawned with a [viewport grant](lua/system/tty.md#viewport) — and fails when the port has no input controller or already has an open surface.

### TerminalProcess

| Method | Returns | Description |
|--------|---------|-------------|
| `send(event)` | `boolean, error` | Forward one canonical TTY event to the child |
| `done()` | channel | One completion result after reaping, output drain, and terminal finalization, then closes |
| `pid()` | `integer, error` | Host process ID; `errors.UNAVAILABLE` when the backend has no host PID |
| `status()` | `string, error` | `"running"` or `"done"`, with the failure error when it failed |
| `close()` | `boolean, error` | Request termination without blocking; await `done()` for completion |

`send` accepts the key, mouse, resize, focus, and paste records described in [TTY](lua/system/tty.md#event-types). Sending after completion returns an error. When the input queue is full, discrete events return retryable `errors.UNAVAILABLE`, while transient mouse motion can be dropped.

The completion result has an optional `exit` record (`code`, optional `signal` and `error`) and a separate `terminal_error` for proxy or shutdown failures. `close()` requests SIGHUP, escalates to SIGKILL if needed, and reaps the child. Repeated calls are harmless.

## Permissions

Exec operations are subject to security policy evaluation.

| Action | Resource | Description |
|--------|----------|-------------|
| `exec.get` | Executor ID | Acquire an executor resource |
| `exec.run` | Command | Execute a specific command |
| `exec.mount` | Source path | Authorize each Docker bind mount, with `target` and `read_only` attributes |

`exec.run` is evaluated against the raw command string, with the requested options as metadata:

| Key | Type | Description |
|-----|------|-------------|
| `executor` | string | Acquired executor registry ID |
| `process_group` | boolean? | Requested process-group option |
| `work_dir` | string | Requested working directory, empty when unset |
| `env_names` | string[] | Names of the environment variables passed, sorted; values are not exposed |
| `pty.requested` | boolean | Whether a PTY was requested |
| `pty.width` | number | Resolved PTY columns, present when requested |
| `pty.height` | number | Resolved PTY rows, present when requested |
| `pty.term` | string | Requested `TERM` value, present when requested |

A policy can therefore allow plain commands while restricting the ones that ask for a terminal or a particular working directory.

## Errors

| Condition | Kind | Retryable |
|-----------|------|-----------|
| Invalid ID | `errors.INVALID` | no |
| Command or mount permission denied | `errors.PERMISSION_DENIED` | no |
| Invalid or widened confinement | `errors.INVALID` | no |
| Working directory outside confinement | `errors.PERMISSION_DENIED` | no |
| Unsupported confinement or setup failure | `errors.UNAVAILABLE` | no |
| Process closed | `errors.INVALID` | no |
| Process not started | `errors.INVALID` | no |
| Already started | `errors.INVALID` | no |
| Unclosed quote in command | `errors.INVALID` | no |
| No PTY on the process | `errors.INVALID` | no |
| Terminal port unavailable | `errors.UNAVAILABLE` | no |

See [Error Handling](lua/core/errors.md) for working with errors.

## See Also

- [Executor](system/exec.md) — executor configuration
- [TTY](lua/system/tty.md) — terminal events, surfaces, and viewports
- [Terminal UI](tutorials/tty.md) — a shell that hosts a PTY child in a viewport
