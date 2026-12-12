---
title: "Streams"
description: "Stream read/write operations for handling data efficiently. Read and write chunks, inspect capabilities, and handle scanner errors."
---

# Streams
<secondary-label ref="function"/>
<secondary-label ref="process"/>

Streams provide incremental I/O for sources such as HTTP request bodies. The modules that own the underlying data create stream objects. This page is an API reference; the scanner loop uses an application-defined `process(token)` callback.

## Obtaining a Stream

```lua
-- From HTTP request body
local stream, err = req:stream()
if err then return nil, err end
```

The request supplies the stream. The stream module has no public constructor.
A [filesystem](lua/storage/filesystem.md) volume returns an `fs.File` from
`volume:open()`. That type has its own read, EOF, sync and scanner contracts.

## Reading

```lua
local chunk, err = stream:read(size)
```

| Parameter | Type | Description |
|-----------|------|-------------|
| `size` | integer | Bytes to read (omitted or 0 selects the default 32 KiB chunk) |

**Returns:** `string, error` — `nil, nil` on EOF

A read returns at most one chunk. A short read can precede more data.
The current dispatcher caps each read at 64 KiB. Check the error and
continue until EOF. For a total byte limit, count bytes across calls.

## Writing

```lua
local bytes, err = stream:write(data)
```

| Parameter | Type | Description |
|-----------|------|-------------|
| `data` | string | Data to write |

**Returns:** `integer, error` — bytes written

Check the error before using the count. A write failure can occur after the provider has accepted part of the data.

## Seeking

```lua
local pos, err = stream:seek(whence, offset)
```

| Parameter | Type | Description |
|-----------|------|-------------|
| `whence` | string | `"set"`, `"cur"`, or `"end"` |
| `offset` | integer | Offset in bytes |

**Returns:** `integer, error` — new position

## Flushing

```lua
local ok, err = stream:flush()
```

`flush` asks the provider to flush buffered data. If the provider has no flush operation, the call succeeds without doing any work.

## Stream Information

```lua
local info, err = stream:stat()
```

| Field | Type | Description |
|-------|------|-------------|
| `size` | integer | Total size (-1 if unknown) |
| `position` | integer | Current position in bytes (-1 when unavailable) |
| `readable` | boolean | Can read |
| `writable` | boolean | Can write |
| `seekable` | boolean | Can seek |

## Closing

```lua
local ok, err = stream:close()
```

The owner should call `close` once and check its result. The handle is removed even when finalization fails. Closing an already removed handle returns `false` and an error.

## Scanner

Create a scanner that tokenizes stream content:

```lua
local scanner, err = stream:scanner(split)
```

| Parameter | Type | Description |
|-----------|------|-------------|
| `split` | string | `"lines"`, `"words"`, `"bytes"`, `"runes"` |

### Scanner Methods

```lua
local has_more, err = scanner:scan()  -- advance to next token
local token = scanner:text()           -- current token
local err_msg = scanner:err()          -- scanner error if any
```

```lua
while true do
    local has_token, err = scanner:scan()
    if err then return nil, err end
    if not has_token then
        local scan_err = scanner:err()
        if scan_err then return nil, scan_err end  -- raw scanner error string
        break  -- clean EOF
    end
    process(scanner:text())
end
```

When `scan()` returns `false`, check `scanner:err()` before treating the result
as EOF. Tokenization and underlying read failures are stored on the scanner and
do not appear in `scan()`'s second return value.

## Errors

| Condition | Kind |
|-----------|------|
| Invalid whence/split type | raised as a Lua error (not returned) |
| Stream closed | `INTERNAL` |
| Not readable/writable | `INTERNAL` |
| Read/write failure | `INTERNAL` |
