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
| `timeout` | duration/number | Request timeout as a duration string or numeric seconds. Both `"250ms"` and `0.25` request a quarter second. |

Pagination-aware calls accept `page` and `page_size` as whole numbers in signed 32-bit range. Use positive values for explicit paging or omit them for service defaults. Inspect the returned page and page size before requesting the next page.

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

A string containing `org/name` selects a named module. A bare string selects a module ID. You can also pass a table with `id`, an `org` and `name` pair, or `full_name`. Choose one form per request.

### List Options

| Option | Values |
|--------|--------|
| `organization_id` / `org` | string |
| `visibility` | `public`, `private`, `internal` |
| `type` | `library`, `application`, `agent`, `plugin` |
| `sort_order` | `name_asc`, `name_desc`, `created_desc`, `updated_desc`, `downloads_desc` |

### Search Options

Pass a nonempty query to `hub.modules.search(query, opts)`. List filters such as `org` and `sort_order` do not carry over to search.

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

Use a version string or a table with one selector, such as `{id="ver_3"}`, `{version="1.2.3"}` or `{label="stable"}`. A plain string selects a version, even when it looks like a label.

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

The listing returns a page of releases. `include_yanked = true` includes withdrawn versions. Check each record’s `yanked` flag. A version record has its own `id`, parent `module_id`, `version`, `digest` and `size_bytes`. Module and release timestamps use UTC RFC3339 strings, with an empty string for an absent timestamp.

`hub.versions.inspect` reads the WAPP and reports `version`, `digest`, `size_bytes`, `protected`, `cache_path`, `entry_count`, `entry_kinds` and `requirements`. Each requirement includes a name, description, textual default and targets with `entry` and `path`. For original entry values, open the package.

### Package Handle

`hub.versions.open` looks up the artifact, reuses a valid cache entry or downloads the bundle, and returns a handle with the fields `version`, `digest`, and `packed`:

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

Keep the package open while reading its resources. Close it on both success and failure. Omitting `kind` includes all entries. An empty kind array matches none. Entry `data` is returned without resolving `${env:...}` references.

## Dependencies

To use options without specifying a version, pass `nil` in the second slot, as in `hub.dependencies.get("wippy/terminal", nil, {timeout="2s"})`. The result contains `items`. Reverse lookups through `hub.dependents.get` take options directly in the second slot and return a paginated result.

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

Forward edges have `org`, `name` and `version_constraint`. Reverse edges have `org`, `name`, the consuming release’s `version` and its `constraint`.

## Files

```lua
local files, err = hub.files.list("wippy/terminal", "1.0.0")
```

| Function | Description |
|----------|-------------|
| `hub.files.list(module, version, opts?)` | List files for a version (`version` required); returns `{items, total, page, page_size}` |

Each file record contains `path` and `size_bytes`. Use an opened package for embedded file contents.

## Cache

The cache inventory follows the project lock’s vendor directory. It returns an array directly. A missing lock supplies no pins. Preview the candidates with `dry_run = true` before pruning. Omitting the flag performs deletion.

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

Check the status result before using any identity fields.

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

`status` contains `authenticated`, `registry`, and `orgs`. Identity fields (`username`, `user_id`, `scope`, `expires_at`, `expired`) are optional even when authenticated. Organization records have `id`, `name`, `display_name` and `role`.

Malformed input or a request failure returns an error. A validation rejection can return a successful status response with `authenticated = false`. Only successful validation installs a new runtime override. Logging out clears that registry’s runtime override. Other configured credential sources may still provide an identity.

## Permissions

Each top-level `hub.*` operation checks the matching action name, such as `hub.modules.list`, `hub.versions.open`, `hub.dependencies.get`, `hub.files.list`, `hub.auth.status`, or `hub.cache.prune`. Actions that address a module use the supplied module reference as the security resource; authentication actions use the registry URL. Package-handle methods do not perform another permission check after the authorized `hub.versions.open` call.

## See Also

- [CLI Reference](guides/cli.md) — `wippy readme`, `wippy search`, `wippy publish`
- [Publishing Guide](guides/publishing.md)
