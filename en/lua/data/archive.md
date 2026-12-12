---
title: "Archive"
description: "Read, scan, extract and create ZIP and TAR archives in Lua."
---

# Archive
<secondary-label ref="function"/>
<secondary-label ref="io"/>
<secondary-label ref="encoding"/>

Use `archive.open` for named lookups, `archive.scan` for one forward pass, and `archive.create` for a new archive. Declare `archive` in the executable entry's modules list. Declare `fs` too when acquiring a filesystem.

## Loading

```lua
local archive = require("archive")
local fs = require("fs")
```

Opening and scanning require `archive.read`. Creation requires `archive.write`. Check filesystem acquisition separately.

## Formats

`archive.formats()` returns the registered names. The built-in codecs support these operations.

| Format | Random read | Sequential scan | Write |
|--------|:-----------:|:---------------:|:-----:|
| `zip` | yes | yes, local headers | yes |
| `tar` | yes | yes | yes |
| `tar.gz` | no | yes | yes |
| `tar.zst` | no | yes | yes |

A nonempty `format` selects a registered name. Omit it for detection by header, then filename suffix when available. A filesystem and path supply a name. Raw bytes, open files and sequential scans supply no filename. Use `tar.gz` as the format name even when the file ends in `.tgz`. Format detection cannot establish that every member is readable.

## Options

Pass an options table to the constructor. Unknown fields and invalid values return `errors.INVALID`. Use nonnegative integer limits. Zero selects the default.

| Key | Default | Scope |
|-----|---------|-------|
| `format` | detection | Registered codec name |
| `max_entries` | 100000 | Input members, including directories |
| `max_total_bytes` | 2 GiB | Uncompressed file output per `extract_all` call |
| `max_file_bytes` | 1 GiB | Uncompressed bytes per member read |
| `max_inline_bytes` | 16 MiB | Whole-value `reader:read(name)` |
| `buffer_bytes` | 64 KiB | Copy buffer for extraction and writer additions |

Track a separate job budget across repeated named reads, single-member extractions or multiple bulk calls. Account for input strings, directory indexes, codec state, concurrent copies and retained results when estimating memory. A byte-string source already holds the archive in memory.

## Reading — Random Access

Use `archive.open(volume, path, opts)`, `archive.open(file, opts)`, `archive.open(bytes, opts)` or `archive.open(random_reader, opts)`. A lone string is archive content. A volume and path let the module open and close its backing file. Keep a supplied file or external reader alive until all member streams and the archive reader are closed.

The backing file needs random reads. An external reader must implement `io.ReaderAt` and report `Size()`. An optional `Name()` provides a filename hint. A [cloud storage](lua/storage/cloud.md) reader from `open_reader` is one example.

```lua
local function read_manifest()
    local uploads, fs_err = fs.get("app:uploads")
    if fs_err then return nil, fs_err end
    local r, open_err = archive.open(uploads, "incoming.zip", {max_inline_bytes = 65536})
    if open_err then return nil, open_err end
    local data, read_err = r:read("manifest.txt")
    local _, close_err = r:close()
    if read_err then return nil, read_err end
    if close_err then return nil, close_err end
    return data
end
```

### entries

Iterate metadata using `for entry in r:entries() do ... end`. ZIP opens the central directory. Random TAR builds an offset index by walking the source. Entries expose `name`, `size`, `compressed_size`, `is_dir`, `mode`, `modified`, `method`, `crc32` and `type`. Use `size` for uncompressed length. TAR can report zero for unavailable compressed size and CRC.

### stat

`r:stat(name)` returns metadata and an optional error. Check `is_dir` before reading a body. A zero-byte file is distinct from a directory. For ZIP and TAR, duplicate names appear in iteration but named lookup selects the first occurrence. Check uniqueness if required.

### read

`r:read(name)` returns the member as a string and an optional error. An empty file returns an empty string. Use a stream for large members.

### stream

`r:stream(name)` returns a [stream](lua/core/stream.md) and an optional error. This helper counts the actual bytes while the caller keeps the archive reader open.

```lua
local function member_size(r, name)
    local member, open_err = r:stream(name)
    if open_err then return nil, open_err end
    local total = 0
    while true do
        local chunk, err = member:read(65536)
        if err then member:close() return nil, err end
        if not chunk then break end
        total = total + #chunk
    end
    local _, close_err = member:close()
    if close_err then return nil, close_err end
    return total
end
```

### extract

`r:extract(name, dest_fs, dest_path?)` returns a boolean and optional error. Supply a validated relative target when the destination differs from the member name. The default destination is the member name.

### extract_all

`r:extract_all(dest_fs, opts?)` and `walker:extract_all(dest_fs, opts?)` return the number of files copied and an optional error. Directories do not increment the count.

- `strip = 1` removes one leading path component. Names with nothing left are skipped.
- `filter = function(e) return not e.is_dir end` receives the original metadata. Returning false skips the member. Raising an error stops extraction.
- `prefix = "job123/"` prepends a directory to the remaining name. Include the separator.

Use a fresh staging directory and validate the intended destination mapping, including uniqueness. The module checks the resulting relative path. Bulk extraction skips rejected paths. An error can leave earlier files in place. Verify expected files and directories before publishing.

## Reading — Sequential Scan

`archive.scan(source, opts?)` accepts a readable stream, an open file or bytes. Check the returned error before iteration. The iterator can raise while advancing. This helper counts file occurrences and releases the walker even when traversal fails.

```lua
local function count_files(source)
    local walker, err = archive.scan(source, {format = "tar.gz"})
    if err then return nil, err end
    local ok, result = pcall(function()
        local count = 0
        for entry, member in walker:walk() do
            if not entry.is_dir then count = count + 1 end
        end
        return count
    end)
    local _, close_err = walker:close()
    if not ok then return nil, result end
    if close_err then return nil, close_err end
    return result
end
```

Consume a file's member stream inside its iteration. Advancing invalidates the previous member, including when the loop reaches the end. Directory entries have no member stream. Keep the source alive and release it according to its own contract.

ZIP scanning uses local headers. A deflated entry with a trailing data descriptor can be read sequentially. A stored entry with a trailing descriptor requires a different access plan. For a ZIP upload with unknown producer settings, stage a checked copy to a seekable file before opening it. Validate required bodies separately and remove the staging file after use.

## Writing

Use `archive.create(volume, path, opts)` or `archive.create(dest, opts)` with a writable file or stream. Supply an explicit format for a destination without a filename. Invalid constructor options and unknown codecs are rejected before a volume path is opened. Valid creation can truncate an existing file. Choose a fresh target and publish only after checking finalization.

```lua
local function write_notes(volume, fresh_path)
    local w, err = archive.create(volume, fresh_path, {format = "zip"})
    if err then return nil, err end
    local _, add_err = w:add("notes.txt", "hello", {method = "deflate"})
    local ok, close_err = w:close()
    if add_err then return nil, add_err end
    if close_err then return nil, close_err end
    return ok
end
```

### add

`w:add(name, data, opts?)` takes literal string content or a readable source. TAR formats require `size` in uncompressed bytes for a streamed member. Strings supply their own size. ZIP supports `method = "store"` or `"deflate"`. Check compatibility with the intended reader, particularly for stored ZIP entries with descriptors.

### add_file

`w:add_file(name, source_fs, source_path, opts?)` reads a file and gets its size from file metadata. Supply a numeric `mode` such as `tonumber("644", 8)` to override the source mode.

### add_dir

`w:add_dir("empty/")` creates a directory entry. Check the boolean and error returned by each addition.

### close

Check the first `w:close()` result. It completes the ZIP central directory or finishes the TAR output and any outer compression. Repeated close is idempotent and cannot establish that the first attempt succeeded. A supplied stream or file remains the caller's responsibility. Preserve earlier write errors even when close succeeds.

## Errors

| Operation or condition | Lua result |
|---|---|
| Invalid constructor option, unknown codec or inline limit | `errors.INVALID` |
| Bulk extraction total exceeded | `errors.INVALID` |
| Codec failure during random open or member open, including some work limits | `errors.INTERNAL` |
| Requested access mode unavailable | `errors.UNAVAILABLE` |
| Missing named entry | `errors.NOT_FOUND` |
| Archive permission denied | `errors.PERMISSION_DENIED` |
| Failure advancing a walker | Raised iteration error |

See [Error Handling](lua/core/errors.md) for working with errors.

## See Also

- [Filesystem](lua/storage/filesystem.md)
- [Stream](lua/core/stream.md)
- [Compression](lua/data/compress.md)
- [Cloud Storage](lua/storage/cloud.md)
