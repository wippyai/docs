---
title: "System"
description: "Query runtime system information including memory usage, garbage collection stats, CPU details, and process metadata."
---

# System
<secondary-label ref="function"/>
<secondary-label ref="process"/>
<secondary-label ref="permissions"/>

The `system` module reports runtime, memory, process, host, supervisor, and cluster state. It also exposes selected runtime controls.

This is an API reference. Most snippets show one isolated operation; controls such as shutdown, runtime tuning, and distributed locks require explicit policy authorization and application-specific failure handling.

## Loading

```lua
local system = require("system")
```

## Runtime Version

```lua
local version = system.version()
```

Returns the local runtime's build identity as one string, including `dev` for an unversioned build. It is not a cluster-wide version or an ordered version value. No `system.read` permission is required.

## Shutdown

Request graceful shutdown of the entire local runtime application. A successful return indicates that the supervisor trigger ran. Shutdown may still be in progress. Use an ordinary return to finish a single job.

```lua
local ok, err = system.exit(0)
if err then return nil, err end
return ok
```

| Parameter | Type | Description |
|-----------|------|-------------|
| `code` | integer | Exit code (0 = success), defaults to 0 |

**Returns:** `boolean, error`

## OS Process Identity

```lua
local uid, uid_err = system.process.uid()
if uid_err then return nil, uid_err end
local gid, gid_err = system.process.gid()
if gid_err then return nil, gid_err end
```

These return the operating-system user and group IDs the runtime process runs as. Each requires `system.read` on `uid` or `gid`, respectively. Windows returns non-retryable `errors.UNAVAILABLE`.

## Listing Modules

List the loaded Lua modules and their metadata:

```lua
local mods, err = system.modules()
```

**Returns:** `table[], error`

Each module table contains:

| Field | Type | Description |
|-------|------|-------------|
| `name` | string | Module name |
| `description` | string | Module description |
| `class` | string[] | Module classification tags |

## Deployment Sources

The `system.source` sub-table reads the normalized deployment baseline: the entry set produced by the sources the application was assembled from, before any registry history is applied.

```lua
local loaded, err = system.source.load()
```

**Returns:** `table, error`

| Field | Type | Description |
|-------|------|-------------|
| `owners` | string[] | Source owners authoritative over the baseline entries |
| `entries` | table[] | Baseline entries with `id`, `kind`, `meta`, `data` |

`owners` is sorted with the application owner first, then the remaining owners alphabetically. The application owner is the string `"application"`.

```lua
local loaded, err = system.source.load()
if err then return nil, err end

for _, owner in ipairs(loaded.owners) do
    print(owner)
end

for _, entry in ipairs(loaded.entries) do
    print(entry.id, entry.kind)
end
```

The load is taken from one stable source generation, so entries and owners always describe the same baseline. Filesystem paths behind each source are runtime-private and are not exposed; a failed load reports a generic internal error rather than leaking the backing path.

**Permission:** `system.read` on `sources`

## Memory Statistics

Read detailed memory statistics:

```lua
local stats, err = system.memory.stats()
```

**Returns:** `table, error`

The statistics table contains:

| Field | Type | Description |
|-------|------|-------------|
| `alloc` | number | Bytes allocated and in use |
| `total_alloc` | number | Cumulative bytes allocated |
| `sys` | number | Bytes obtained from system |
| `heap_alloc` | number | Bytes allocated on heap |
| `heap_sys` | number | Bytes obtained for heap from system |
| `heap_idle` | number | Bytes in idle spans |
| `heap_in_use` | number | Bytes in non-idle spans |
| `heap_released` | number | Bytes released to OS |
| `heap_objects` | number | Number of allocated heap objects |
| `stack_in_use` | number | Bytes used by stack allocator |
| `stack_sys` | number | Bytes obtained for stack from system |
| `mspan_in_use` | number | Bytes of mspan structures in use |
| `mspan_sys` | number | Bytes obtained for mspan from system |
| `num_gc` | number | Number of completed GC cycles |
| `next_gc` | number | Target heap size for next GC |

## Current Allocation

Read the number of bytes currently allocated:

```lua
local bytes, err = system.memory.allocated()
```

**Returns:** `number, error`

## Heap Objects

Read the number of allocated heap objects:

```lua
local count, err = system.memory.heap_objects()
```

**Returns:** `number, error`

Each call to `allocated()` or `heap_objects()` takes a fresh sample. To compare bytes and objects at the same instant, read `system.memory.stats()` once and use its `alloc` and `heap_objects` fields.

## Memory Limit

The Go runtime applies a soft memory limit across the process. To estimate the memory it tracks, subtract `heap_released` from `sys` in one memory snapshot. External allocations can raise process memory use beyond this measure.

Set the limit in bytes and return its previous value:

```lua
local prev, err = system.memory.set_limit(1024 * 1024 * 100)
```

| Parameter | Type | Description |
|-----------|------|-------------|
| `limit` | integer | Memory limit in bytes, -1 for unlimited |

**Returns:** `number, error`

Read the current memory limit:

```lua
local limit, err = system.memory.get_limit()
```

**Returns:** `number, error`

Use `get_limit()` for observation. Calling `set_limit(-1)` disables the limit and subsequent reads return `9223372036854775807` (MaxInt64). Zero can cause nearly continuous collection. Other negative inputs return an error.

If your component owns the setting, check the setter error and keep the previous integer intact for restoration. Converting it to floating point can lose precision. Coordinate changes across callers so cleanup cannot overwrite a newer setting.

## Force GC

Wait for a garbage collection to complete. Success returns `true`. The call can delay the caller and gives no guarantee about how much memory is reclaimed.

```lua
local ok, err = system.gc.collect()
```

**Returns:** `boolean, error`

## GC Target Percentage

Set the garbage-collection target percentage and return its previous value. At 100 percent, the Go runtime targets growth roughly equal to the live heap plus GC roots. The soft memory limit can reduce that target.

A negative percentage disables percentage-based pacing. The getter then returns `-1`. Memory pressure under the soft limit and explicit collection requests can still trigger collection.

```lua
local prev, err = system.gc.set_percent(200)
```

| Parameter | Type | Description |
|-----------|------|-------------|
| `percent` | integer | GC target percentage |

**Returns:** `number, error`

Read the current garbage-collection target percentage:

```lua
local percent, err = system.gc.get_percent()
```

**Returns:** `number, error`

## Goroutine Count

Read the process-wide goroutine count, including goroutines waiting for work or I/O.

```lua
local count, err = system.runtime.goroutines()
```

**Returns:** `number, error`

## GOMAXPROCS

Call `max_procs()` without arguments to read the current limit on parallel execution of Go code. Supplying an argument, even `nil`, selects the control path. A successful update returns the previous process-wide value.

```lua
-- Get current value
local current, err = system.runtime.max_procs()
if err then return nil, err end

-- Set new value
local prev, err = system.runtime.max_procs(4)
if err then return nil, err end
```

| Parameter | Type | Description |
|-----------|------|-------------|
| `n` | integer | If provided, sets GOMAXPROCS (must be > 0) |

**Returns:** `number, error`

## CPU Count

Read the number of logical CPUs available to the process at startup. This can differ from the current `GOMAXPROCS` value.

```lua
local cpus, err = system.runtime.cpu_count()
```

**Returns:** `number, error`

## Process ID

Read the current operating-system process ID:

```lua
local pid, err = system.process.pid()
```

**Returns:** `number, error`

## Hostname

Read the system hostname:

```lua
local hostname, err = system.process.hostname()
```

**Returns:** `string, error`

## Working Directory

Read the runtime's current working directory:

```lua
local dir, err = system.process.cwd()
```

**Returns:** `string, error`

## Process Hosts

List process hosts with worker and queue statistics:

```lua
local hosts, err = system.hosts.list()
```

**Returns:** `table[], error`

Each host table contains:

| Field | Type | Description |
|-------|------|-------------|
| `id` | string | Host registry ID |
| `workers` | number | Worker pool size |
| `processes` | number | Active processes on this host |
| `executed` | number | Total steps executed |
| `stolen` | number | Work items taken from other workers in this scheduler |
| `queue_depth` | number | Items in the global queue, excluding worker-local queues |

List processes running on a specific host:

```lua
local procs, err = system.hosts.processes("app:host")
```

| Parameter | Type | Description |
|-----------|------|-------------|
| `host_id` | string | Host registry ID |

**Returns:** `table[], error`

An empty result can mean the host has no processes or that the host is no longer available. The standard host manager enables stats collection for future snapshots on lookup. A process can have no stats yet.

Each process table contains:

| Field | Type | Description |
|-------|------|-------------|
| `pid` | string | Process ID |
| `host` | string | Host ID |
| `source` | string | Source entry ID |
| `state` | string | Process state |
| `steps` | number | Steps executed |
| `started_at` | number | Start timestamp (nanoseconds) |
| `parent` | string | Parent PID (omitted if none) |
| `actor_id` | string | Actor ID (omitted if none) |
| `stats` | table | Process-specific stats (optional) |

## Service State

Read the state of a supervised service:

```lua
local state, err = system.supervisor.state("namespace:service")
```

| Parameter | Type | Description |
|-----------|------|-------------|
| `service_id` | string | Service ID (e.g., "namespace:service") |

**Returns:** `table, error`

The state table contains:

| Field | Type | Description |
|-------|------|-------------|
| `id` | string | Service ID |
| `status` | string | Current status |
| `desired` | string | Desired status |
| `retry_count` | number | Number of retries |
| `last_update` | number | Last update timestamp (nanoseconds) |
| `started_at` | number | Start timestamp (nanoseconds) |
| `details` | string | Optional details (formatted) |

## All Service States

List the states of all supervised services:

```lua
local states, err = system.supervisor.states()
```

**Returns:** `table[], error`

Each state table has the same format as `system.supervisor.state()`. Match services by `id` across calls. A service can disappear between listing and lookup. A missing service causes the single lookup to return `nil` and an error. Check the error before interpreting `status`.

## Cluster Primitives

The `system.node`, `system.cluster`, `system.raft`, and `system.lock` sub-tables expose the clustering layer. They are most useful when [clustering is enabled](guides/cluster.md); on a standalone node they degrade predictably — `system.raft.*` reports "raft not available", `system.cluster` reports just the local node, and `system.lock` requires the Raft-backed KV store that clustering provides.

Read calls report this node's local view of committed state and do not block on the network.

### Node Identity

`system.node` reports the current node's identity in the cluster.

```lua
local id, err = system.node.id()      -- this node's ID
local addr, err = system.node.addr()  -- advertised network address
local role, err = system.node.role()  -- "leader" | "voter" | "standby" | "non-member"
```

| Function | Returns | Notes |
|----------|---------|-------|
| `system.node.id()` | `string, error` | Node ID from the relay context |
| `system.node.addr()` | `string, error` | Advertised address (e.g. `10.0.0.1:7946`); errors if membership is unavailable |
| `system.node.role()` | `string, error` | Raft role of this node; returns `"non-member"` (no error) when Raft is not running |

**Permission:** `system.read` on `node`.

### Cluster Membership

`system.cluster` reports cluster membership and the current leader.

```lua
local members, err = system.cluster.members()  -- array of node tables
local leader, err = system.cluster.leader()    -- leader node ID, or "" if unknown
local n, err = system.cluster.size()           -- count of visible members
```

`system.cluster.members()` returns an array of node tables. When known, the local node is included once and sorts first. Check `is_local` to identify it.

| Field | Type | Description |
|-------|------|-------------|
| `id` | string | Node ID |
| `is_local` | boolean | True for the calling node |
| `addr` | string | Advertised address (omitted when unknown) |
| `meta` | table | String-to-string gossip metadata (omitted when none) |
| `link` | table | Optional connection to a remote member. `remote` is the observed socket address and `dialed` indicates whether this node opened the connection. |

| Function | Returns | Notes |
|----------|---------|-------|
| `system.cluster.members()` | `table[], error` | Errors if no membership information is reachable |
| `system.cluster.leader()` | `string, error` | Current Raft leader's ID; `""` (no error) when the leader is unknown or Raft is absent |
| `system.cluster.size()` | `number, error` | Count of visible members; `0` when no membership info is available |

**Permission:** `system.read` on `cluster`.

### Raft State

`system.raft` reads this node's local view of the Raft consensus core. Every function returns `nil, error` ("raft not available") when Raft is not running on this node.

```lua
local leader, err = system.raft.is_leader()      -- boolean
local member, err = system.raft.is_member()      -- boolean: voter or standby
local role, err = system.raft.role()             -- same values as system.node.role()
local term, err = system.raft.term()             -- current Raft term
local idx, err = system.raft.commit_index()      -- highest committed log index
local stats, err = system.raft.stats()           -- raw stats map (string -> string)
```

| Function | Returns | Notes |
|----------|---------|-------|
| `system.raft.is_leader()` | `boolean, error` | True iff this node is the current leader |
| `system.raft.is_member()` | `boolean, error` | True iff this node is a voter or standby in the committed configuration |
| `system.raft.role()` | `string, error` | `"leader"` / `"voter"` / `"standby"` / `"non-member"` |
| `system.raft.term()` | `number, error` | Current term; `0` if unavailable from stats |
| `system.raft.commit_index()` | `number, error` | Highest committed log index on this node |
| `system.raft.stats()` | `table, error` | Full raw stats map; keys and values are strings |

**Permission:** `system.read` on `raft`, except `system.raft.stats()` which requires `system.read` on `raft_stats`.

### Distributed Locks

`system.lock` provides cluster-wide mutual exclusion. A lock is a globally unique name owned by the calling process. The Raft-backed system KV store admits one holder per name. Release the lock explicitly on both success and failure. The runtime can clean up locks when it observes a holder exit. A node disappearing from discovery alone does not establish that the holder exited.

```lua
local ok, err = system.lock.acquire("orders.migration")
if not ok then
  -- err has kind errors.ALREADY_EXISTS when the name is held, even by this process.
  -- Apply the caller's retry and backoff policy for that case if needed.
  return nil, err
end

-- critical section: only one holder cluster-wide
local released, release_err = system.lock.release("orders.migration")
if release_err then
  return nil, release_err
end
return released
```

Acquisition does not wait for an existing holder to release the name. An occupied name returns `false` with an error. Callers provide any required retry and backoff. Only the current holder can release a lock. Check the boolean even when the error is nil.

| Function | Returns | Outcomes |
|----------|---------|----------|
| `system.lock.acquire(name)` | `boolean, error` | `true, nil` acquired; `false, error` already held (kind `errors.ALREADY_EXISTS`); `nil, error` on failure |
| `system.lock.release(name)` | `boolean, error` | `true, nil` released; `false, nil` not held or held by another process; `nil, error` on failure |

| Parameter | Type | Description |
|-----------|------|-------------|
| `name` | string | Cluster-wide lock name |

**Permission:** `system.lock` on the lock `name` (so policy can restrict which names a caller may lock).

## Permissions

Security policy evaluation applies to system operations.

| Action | Resource | Description |
|--------|----------|-------------|
| `system.read` | `memory` | Read memory statistics |
| `system.read` | `memory_limit` | Read memory limit |
| `system.control` | `memory_limit` | Set memory limit |
| `system.read` | `gc_percent` | Read GC percentage |
| `system.gc` | `gc` | Force garbage collection |
| `system.gc` | `gc_percent` | Set GC percentage |
| `system.read` | `goroutines` | Read goroutine count |
| `system.read` | `gomaxprocs` | Read GOMAXPROCS |
| `system.control` | `gomaxprocs` | Set GOMAXPROCS |
| `system.read` | `cpu` | Read CPU count |
| `system.read` | `pid` | Read process ID |
| `system.read` | `uid` | Read OS user ID |
| `system.read` | `gid` | Read OS group ID |
| `system.read` | `hostname` | Read hostname |
| `system.read` | `cwd` | Read working directory |
| `system.read` | `hosts` | List hosts / host processes |
| `system.read` | `modules` | List loaded modules |
| `system.read` | `sources` | Load the deployment source baseline |
| `system.read` | `supervisor` | Read supervisor state |
| `system.read` | `node` | Read this node's identity |
| `system.read` | `cluster` | Read cluster membership and leader |
| `system.read` | `raft` | Read Raft state |
| `system.read` | `raft_stats` | Read the raw Raft stats map |
| `system.lock` | `<lock name>` | Acquire or release a distributed lock |
| `system.exit` | - | Trigger system shutdown |

## Errors

| Condition | Kind | Retryable |
|-----------|------|-----------|
| Permission denied (`system.source.load`, `system.lock.*`) | `errors.PERMISSION_DENIED` | no |
| Permission denied (all other calls) | `errors.INVALID` | no |
| Invalid argument | `errors.INVALID` | no |
| Missing required argument | `errors.INVALID` | no |
| Code manager unavailable | `errors.INTERNAL` | no |
| Service info unavailable | `errors.INTERNAL` | no |
| OS error (hostname, cwd) | `errors.INTERNAL` | no |
| Raft not running on this node | `errors.INTERNAL` | no |
| Membership unavailable | `errors.INTERNAL` | no |
| Lock already held | `errors.ALREADY_EXISTS` | no |
| Lock service unavailable (no Raft on this node) | `errors.INTERNAL` | no |

See [Error Handling](lua/core/errors.md) for working with errors.
