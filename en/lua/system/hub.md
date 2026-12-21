---
title: "Hub"
description: "Browse Wippy Hub metadata and artifacts, manage credentials, and inspect the local artifact cache from Lua."
---

# Hub

The `hub` module reads Wippy Hub modules, versions, dependencies, files, artifacts, and READMEs. It also manages the runtime's Hub credential override and can remove unpinned artifacts from the local cache.

This is an API reference. Catalog coordinates are illustrative; artifact, authentication, and cache operations require matching network access, credentials, lock state, and security policies.

## Loading

```lua
local hub = require("hub")
```

## Per-call Options

Network-backed catalog and artifact calls accept an optional options table with these common keys:

| Key | Type | Description |
|-----|------|-------------|
| `registry` | string | Registry URL override |
| `token` | string | API token override |
| `timeout` | duration/number | Request timeout (e.g. `"3m"` or seconds) |

Pagination-aware calls also accept `page` and `page_size`.

Authentication calls take a registry URL directly. Cache calls and package-handle methods use their own options described below.

## Modules

```lua
local result, err = hub.modules.list({
    org = "wippy",
    visibility = "public",
    type = "library",
    sort_order = "downloads_desc",
    page = 1,
    page_size = 20,
})
-- result = { items, total, page, page_size }
```

| Function | Description |
|----------|-------------|
| `hub.modules.list(opts?)` | List modules with filters |
| `hub.modules.search(query, opts?)` | Search by query string |
| `hub.modules.get(module, opts?)` | Fetch module by `org/name` or module id |
| `hub.modules.readme(module, opts?)` | Fetch README; returns `{content, filename, version}` |

`module` is `"org/name"`, a module ID, or a table with `id`, with `org` and `name`, or with `full_name`.

### List Options

| Option | Values |
|--------|--------|
| `organization_id` / `org` | string |
| `visibility` | `public`, `private`, `internal` |
| `type` | `library`, `application`, `agent`, `plugin` |
| `sort_order` | `name_asc`, `name_desc`, `created_desc`, `updated_desc`, `downloads_desc` |

### Search Options

`hub.modules.search(query, opts)` needs a query. The list options do not apply to it.

| Option | Values |
|--------|--------|
| `keywords` | array of strings |
| `license` | string |
| `include_deprecated` | boolean |

### README

```lua
local readme, err = hub.modules.readme("wippy/terminal", {
    version = "1.2.3"
})
if err then return nil, err end
return readme.content
```

`version` is a version string or a table with one of `id`, `version` and `label`.

## Versions

```lua
local versions, err = hub.versions.list("wippy/terminal", {
    include_yanked = false,
    page_size = 50,
})

if err then return nil, err end
local v, version_err = hub.versions.get("wippy/terminal", "1.0.0")
if version_err then return nil, version_err end
return versions, v
```

| Function | Description |
|----------|-------------|
| `hub.versions.list(module, opts?)` | List versions for a module |
| `hub.versions.get(module, version, opts?)` | Fetch a specific version |
| `hub.versions.inspect(module, version, opts?)` | Inspect a version's artifact (downloads and reads the bundle) |
| `hub.versions.open(module, version, opts?)` | Open a version's artifact as a package handle |

`include_yanked = true` also lists withdrawn versions; they have `yanked = true`. A version has `id`, `module_id`, `version`, `digest` and `size_bytes`.

`hub.versions.inspect` returns `version`, `digest`, `size_bytes`, `protected`, `cache_path`, `entry_count`, `entry_kinds` and `requirements`.

### Package Handle

`hub.versions.open` downloads the artifact, or takes it from the cache, and returns a handle with the fields `version`, `digest`, and `packed`:

```lua
local pkg, err = hub.versions.open("wippy/terminal", "1.2.3")
if err then return nil, err end

local entries, entries_err = pkg:entries({
    kind = "function.lua",       -- string or string[], omit for all kinds
    include_data = false,        -- default true
})
-- include_data=false leaves id, kind and meta on each entry.
local _, close_err = pkg:close()
if entries_err then return nil, entries_err end
if close_err then return nil, close_err end
return entries
```

| Method | Description |
|--------|-------------|
| `pkg:metadata()` | Pack metadata map |
| `pkg:entries(opts?)` | Registry entries in the artifact; `opts.kind` filters, `opts.include_data` (default true) controls the `data` field |
| `pkg:resources()` | Embedded resources list |
| `pkg:fs(resource)` | Read-only filesystem for an embedded resource ID from `pkg:resources()` |
| `pkg:close()` | Release the handle |

Keep the package open while reading its resources, then close it. Entry `data` is returned without resolving `${env:...}` references.

## Dependencies

To pass options without a version, use `nil`: `hub.dependencies.get("wippy/terminal", nil, {timeout = "2s"})`.

```lua
local deps, err = hub.dependencies.get("wippy/terminal", "1.0.0")
if err then return nil, err end
local users, users_err = hub.dependents.get("wippy/terminal")
if users_err then return nil, users_err end
return deps, users
```

| Function | Description |
|----------|-------------|
| `hub.dependencies.get(module, version?, opts?)` | Dependencies for a module version |
| `hub.dependents.get(module, opts?)` | Modules that depend on this one |

A dependency has `org`, `name` and `version_constraint`; a dependent has `org`, `name`, `version` and `constraint`.

## Files

```lua
local files, err = hub.files.list("wippy/terminal", "1.0.0")
```

| Function | Description |
|----------|-------------|
| `hub.files.list(module, version, opts?)` | List files for a version (`version` required); returns `{items, total, page, page_size}` |

A file has `path` and `size_bytes`. Open the package to read embedded files.

## Cache

The cache is the vendor directory of the project lock file.

```lua
local cached, err = hub.cache.list()
-- each entry: { module, version, size, pinned }

if err then return nil, err end
local candidates, preview_err = hub.cache.prune({ dry_run = true })
if preview_err then return nil, preview_err end
return cached, candidates
```

| Function | Description |
|----------|-------------|
| `hub.cache.list()` | List cached artifacts under the vendor directory; `pinned` is `true` when the lock file references the artifact |
| `hub.cache.remove(module, version, opts?)` | Remove one cached artifact; refuses a lock-pinned artifact (kind `errors.CONFLICT`) unless `opts.force` is `true`; returns `true` |
| `hub.cache.prune(opts?)` | Remove every cached artifact the lock file does not reference; with `opts.dry_run = true` nothing is deleted; returns the pruned (or would-be-pruned) entries |

**Permissions:** `hub.cache.list`, `hub.cache.remove` (resource: module name), `hub.cache.prune`

## Authentication

Check the current credential:

```lua
local status, err = hub.auth.status()
if err then return nil, err end
if not status.authenticated then return "signed out" end
return status.username or "signed in"
```

| Function | Description |
|----------|-------------|
| `hub.auth.authenticate(token, registry?)` | Validate the token against the registry and, on success, install it as the runtime override |
| `hub.auth.status(registry?)` | Live-validate the current credential |
| `hub.auth.logout(registry?)` | Clear the runtime token override |

`status` contains `authenticated`, `registry`, and `orgs`. The identity fields `username`, `user_id`, `scope`, `expires_at` and `expired` are optional.

A rejected token is not stored: `authenticate` returns `authenticated = false`. `logout` clears the runtime override only; `WIPPY_TOKEN` or stored credentials may still apply. Load tokens from a protected source, never from Lua or YAML.

## Permissions

Each top-level `hub.*` operation checks the matching action name, such as `hub.modules.list`, `hub.versions.open`, `hub.dependencies.get`, `hub.files.list`, `hub.auth.status`, or `hub.cache.prune`. Actions that address a module use the supplied module reference as the security resource; authentication actions use the registry URL. Package-handle methods do not perform another permission check after the authorized `hub.versions.open` call.

## See Also

- [CLI Reference](guides/cli.md) — `wippy readme`, `wippy search`, `wippy publish`
- [Publishing Guide](guides/publishing.md)
