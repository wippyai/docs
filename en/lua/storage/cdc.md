---
title: "CDC"
description: "Subscribe to Change Data Capture streams from db.cdc.postgres and db.cdc.sqlite sources. List configured sources, open a stream, and receive…"
---

# CDC
<secondary-label ref="storage"/>
<secondary-label ref="stream"/>
<secondary-label ref="nondeterministic"/>

Subscribe to Change Data Capture streams from [`db.cdc.postgres`](system/cdc.md) and [`db.cdc.sqlite`](system/cdc.md) sources. List configured sources, open a stream, and receive row-level change events over a channel. The API is driver-neutral: both kinds return the same source info and the same change events, and differ only in the [capabilities](system/cdc.md#capabilities) they publish.

## Loading

```lua
local cdc = require("cdc")
```

## `list_sources`

List the configured CDC sources the caller is allowed to see:

```lua
local sources, err = cdc.list_sources()
if err then return nil, err end
for _, s in ipairs(sources) do
    print(s.id, s.kind, s.state, s.capabilities.before_images)
end
```

Sources the caller lacks `cdc.source` on are omitted rather than reported as an error.

**Returns:** `table, error`

## `source`

Retrieve one source by its entry ID. A PostgreSQL replication slot name is not an alias:

```lua
local info, err = cdc.source("app:pg_cdc")
if err then return nil, err end
if info == nil then
    return nil, "source is not registered"
end
```

**Returns:** `table, error` (source info, or `nil` if not found)

## `stream`

Open a change stream on a source. The returned `cdc.Stream` exposes a channel that delivers change events:

```lua
local stream, err = cdc.stream("app:pg_cdc", {
    tables = { "public.users", "public.orders" },
    ops    = { "insert", "update" },
    buffer = 128,
})
if err then return nil, err end

-- The caller owns stream until close(), release(), or task cleanup.
```

| Parameter | Type | Default | Description |
|-----------|------|---------|-------------|
| `name` | string | required | Source name (entry ID) |
| `opts.tables` | []string | - | Filter to these tables (omit for all captured tables) |
| `opts.ops` | []string | - | Filter to these operations: `insert`, `update`, `delete`, `truncate` |
| `opts.buffer` | int | 64 | Backlog item capacity (1-65536) |
| `opts.max_bytes` | int | 1048576 | Backlog byte budget for this subscriber (1 MiB) |
| `opts.snapshot` | bool | entry default | Request the snapshot/live handoff for this stream |
| `opts.after` | string | - | Opaque resume cursor from a previous event's `cursor` |

`tables` and `ops` are arrays of non-empty strings with at most 65536 entries each. An omitted or empty array does not filter. An unknown option key or operation is rejected with `errors.INVALID`.

Table names match case-insensitively against the qualified and the bare name, so `orders` selects that table in every captured schema. For SQLite, `items` and `main.items` select the same table. Snapshot rows are filtered by `tables` only; `ops` applies to live changes. This stream delivers the existing rows of one table and then only its updates:

```lua
local stream, err = cdc.stream("app:pg_cdc", {
    tables = {"sales.orders"},
    ops = {"update"},
    snapshot = true,
})
```

A stream receives a snapshot when either `opts.snapshot` is true or the source entry's `snapshot` field is set; snapshot rows arrive first with `op = "snapshot"`, then the stream continues into live changes with no gap. `opts.after` is reserved for drivers that resume from a cursor — every driver shipped today returns `errors.INVALID` ("cdc operation is not supported by this source") for it, including `db.cdc.postgres` when it reports `capture_resume`.

Filters narrow delivery only. Access to a source is granted by the `cdc.subscribe` permission, never by a filter.

**Returns:** `Stream, error`

The delivery channel itself is unbuffered. `buffer` and `max_bytes` bound the subscription backlog behind it.

## Stream Methods

### `channel`

Return the channel that receives change events. The first call subscribes to the source and yields; subsequent calls return the same channel. The first call can return a subscription error. Channel `:receive()` returns `value, true` for a change or for the error that ends the stream, and `nil, false` after closure, so check for a table before reading fields:

```lua
local stream, stream_err = cdc.stream("app:pg_cdc")
if stream_err then return nil, stream_err end
local ch, subscribe_err = stream:channel()
if subscribe_err then
    stream:close()
    return nil, subscribe_err
end

while true do
    local item, ok = ch:receive()
    if not ok then break end
    if type(item) ~= "table" then
        stream:close()
        return nil, item
    end
    local change = item :: cdc.Change

    if change.op == "snapshot" then
        seed_row(change.table, change.after)
    elseif change.op == "insert" then
        handle_new_user(change.table, change.after)
    elseif change.op == "update" then
        handle_update(change.table, change.before, change.after)
    elseif change.op == "delete" then
        handle_delete(change.table, change.before)
    end
end

local _, close_err = stream:close()
if close_err then return nil, close_err end
```

The stream is lazy: construct it, then call `channel()` before generating the writes it should observe. This is live observation, not replay of changes made before the subscription.

When a source terminates a stream with a failure, the channel delivers an error value before it closes. `receive` is an alias for `channel`.

### `close`

Stop the subscription and release the stream. The method is idempotent, and the runtime also closes the stream at the end of the task scope. `release` is an alias for `close`.

```lua
local _, err = stream:close()
if err then return nil, err end
```

## Change Event

A change is a table with these fields:

| Field | Description |
|-------|-------------|
| `op` | Operation: `insert`, `update`, `delete`, `snapshot` or `truncate` |
| `schema` | Table schema |
| `table` | Table name |
| `relation` | Schema-qualified name for PostgreSQL, bare table name for SQLite |
| `before` | Row state before the change (`update`, `delete`). A full row image is guaranteed only when the source has the `before_images` capability; `db.cdc.postgres` fills it from whatever old tuple the WAL carries, which the table's `REPLICA IDENTITY` controls |
| `after` | Row state after the change (`insert`, `update`, `snapshot`; absent for `delete`) |
| `source` | Source entry ID |
| `source_id` | Source entry ID |
| `generation` | Source generation that produced the event |
| `cursor` | Opaque position within the source generation, when the driver reports one |
| `transaction` | Transaction identifier, when the driver reports one |
| `lsn` | Log sequence number of the change (`db.cdc.postgres`); empty when the driver has none |
| `commit_lsn` | LSN of the committing transaction, or the snapshot position for snapshot rows (`db.cdc.postgres`) |
| `xid` | Transaction ID (when applicable) |
| `unchanged` | Columns whose value was not transmitted (unchanged TOAST values) |
| `error` | Driver-reported error description carried on the event |

`before` and `after` are row maps keyed by column name. PostgreSQL delivers every non-null value as a string; SQLite delivers its native values. A SQL null reads as `nil`, the same as an absent column.

On a PostgreSQL update, a column listed in `unchanged` was not transmitted: keep the value you already have.

There is no event that marks the end of a snapshot.

## Source Info

`cdc.source` and each entry of `cdc.list_sources` return the same record:

| Field | Description |
|-------|-------------|
| `id` | Entry ID |
| `kind` | `db.cdc.postgres` or `db.cdc.sqlite` |
| `name` | Source name (the entry ID) |
| `state` | `unknown`, `starting`, `running`, `faulted` or `stopped` |
| `generation` | Current source generation |
| `epoch` | Same value as `generation` |
| `engine` | Engine name, when the driver reports one |
| `db_resource` | Observed SQL resource entry ID (`db.cdc.sqlite`) |
| `slot` | Replication slot name (`db.cdc.postgres`) |
| `publication` | Postgres publication, when configured |
| `tables` | Captured tables, when configured |
| `streaming` | Whether the source is running |
| `failover` | Failover slot mode (`db.cdc.postgres`) |
| `temporary` | Temporary slot (`db.cdc.postgres`) |
| `snapshot` | Entry-level snapshot default |
| `faulted` | Whether the source is in the `faulted` state |
| `error` | Last source error, when one is recorded |
| `admission` | `active`, `snapshots`, `reserved_bytes`, `rejected` |
| `capabilities` | `snapshot`, `capture_resume`, `replayable`, `captures_external_writes`, `before_images`, `coalesced` |

Branch on `capabilities` rather than on `kind`:

```lua
local info, err = cdc.source("app:changes")
if err then return nil, err end
if not info then return nil, "source is not registered" end
if not info.capabilities.before_images then
    -- before is not a guaranteed full row image; keep your own last-known state
end
```

See [CDC sources](system/cdc.md#source-info) for field semantics.

## Permissions

| Action | Resource | Description |
|--------|----------|-------------|
| `cdc.source` | Source entry ID | `cdc.source`; also filters `cdc.list_sources` |
| `cdc.subscribe` | Source entry ID | `cdc.stream`, checked again when the subscription is established |

A denied action returns `errors.PERMISSION_DENIED`. `cdc.stream` does not check that the source exists; `stream:channel()` returns that error.

## Errors

| Condition | Kind |
|-----------|------|
| No context | `errors.INTERNAL` |
| Source name required | `errors.INVALID` |
| Invalid or unknown stream option | `errors.INVALID` |
| `opts.after` with a built-in source | `errors.INVALID` |
| Subscription to an unregistered source | `errors.NOT_FOUND` |
| Source not started, stopped or being replaced | `errors.UNAVAILABLE` |
| Subscription capacity exhausted | `errors.UNAVAILABLE` |
| Permission denied | `errors.PERMISSION_DENIED` |

See [Error Handling](lua/core/errors.md) for working with errors.

## See Also

- [Change Data Capture](system/cdc.md) - Source configuration and capabilities
- [Channel](lua/core/channel.md) - Channel semantics
- [Database](system/database.md) - SQL database services
