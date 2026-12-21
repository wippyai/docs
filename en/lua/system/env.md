---
title: "Environment Variables"
description: "Access environment variables for configuration values, secrets, and runtime settings."
---

# Environment Variables
<secondary-label ref="function"/>
<secondary-label ref="process"/>
<secondary-label ref="permissions"/>

The `env` module reads and updates environment variables exposed by the runtime.

This is an API reference. Its snippets are isolated operations and assume the named variables and security policies already exist.

Variables must be defined in the [Environment System](system/env.md) before they can be accessed. The system controls which storage backends (OS, file, memory) provide values and whether variables are read-only.

## Loading

```lua
local env = require("env")
```

## `get`

Retrieve an environment variable.

```lua
local page_size, err = env.get("PAGE_SIZE")
if err then return nil, err end
return page_size
```

| Parameter | Type | Description |
|-----------|------|-------------|
| `key` | string | Variable name |

**Returns:** `string, error`

A stored value that is missing or empty counts as not set: the default of the variable is returned, or `nil, error` without one.

## `set`

Set a registered variable. Its storage must be writable.

```lua
-- Set runtime configuration
local updated, set_err = env.set("APP_MODE", "production")
if set_err then return nil, set_err end
return updated
```

| Parameter | Type | Description |
|-----------|------|-------------|
| `key` | string | Variable name |
| `value` | string | Value to set |

**Returns:** `boolean, error`

## `get_all`

Read all stored values the caller may read:

```lua
local vars, err = env.get_all()
if err then return nil, err end
local has_stored_page_size = vars["PAGE_SIZE"] ~= nil
return has_stored_page_size
```

**Returns:** `table, error`

The result contains stored values only, without defaults, and leaves out storages that cannot be listed. Use `env.get` to check a single setting. Do not log the values: they can contain credentials.

## Permissions

Security policy evaluation applies to environment access.

### Security Actions

| Action | Resource | Description |
|--------|----------|-------------|
| `env.get` | Variable name | Read environment variable |
| `env.set` | Variable name | Write environment variable |

`get_all` has no dedicated security action: it returns only the variables for which the `env.get` action is permitted, filtering each variable name through `env.get`.

### Checking Access

```lua
local security = require("security")

if security.can("env.get", "DATABASE_URL") then
    local url, err = env.get("DATABASE_URL")
    if err then return nil, err end
end
```

See [Security Model](system/security.md) for policy configuration.

## Errors

| Condition | Kind | Retryable |
|-----------|------|-----------|
| Empty key | `errors.INVALID` | no |
| Variable not found | `errors.NOT_FOUND` | no |
| Permission denied or read-only write | `errors.PERMISSION_DENIED` | no |
| Missing runtime context or environment registry | `errors.INTERNAL` | no |

See [Error Handling](lua/core/errors.md) for working with errors.

## See Also

- [Environment System](system/env.md) - Configure storage backends and variable definitions
