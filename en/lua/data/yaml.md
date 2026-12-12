---
title: "YAML Encoding"
description: "Parse YAML documents into Lua tables and serialize Lua values to YAML strings."
---

# YAML Encoding
<secondary-label ref="function"/>
<secondary-label ref="process"/>
<secondary-label ref="workflow"/>
<secondary-label ref="encoding"/>

The `yaml` module serializes Lua tables as YAML and parses YAML documents into Lua values.

This is an API reference. Output-only expressions illustrate successful encoding; examples that consume a value capture the optional second `error` return.

## Loading

```lua
local yaml = require("yaml")
```

Add `yaml` to the executable entry's `modules:` list before requiring it.

## Encoding

### `encode`

Encode a Lua table as YAML:

```lua
-- Simple key-value
local config = {
    name = "myapp",
    port = 8080,
    debug = true
}
local out, err = yaml.encode(config)
if err then return nil, err end
-- YAML mapping containing name, port, and debug.

-- Arrays become YAML lists
local items = {"apple", "banana", "cherry"}
yaml.encode(items)
-- - apple
-- - banana
-- - cherry

-- Nested structures
local server = {
    http = {
        address = ":8080",
        timeout = "30s"
    },
    database = {
        host = "localhost",
        port = 5432
    }
}
yaml.encode(server)
```

| Parameter | Type | Description |
|-----------|------|-------------|
| `data` | table | Lua table to encode |
| `options` | table? | Optional encoding options |

Use a dense list for a sequence and string keys for a mapping. Mixing sequence indices and mapping keys in the same table fails even inside a nested value. To label a list, encode `{label = "red", items = {1, 2}}`. Keep the label and items on the same mapping and the indices inside the list.

#### Options

| Field | Type | Description |
|-------|------|-------------|
| `field_order` | string[] | Custom field order; listed fields appear in this order |
| `sort_unordered` | boolean | Sort fields not in `field_order` alphabetically |

```lua
-- Control field order in output
local entry = {
    zebra = 1,
    alpha = 2,
    name = "test",
    kind = "demo"
}

-- Fields appear in specified order, remaining sorted alphabetically
local result, encode_err = yaml.encode(entry, {
    field_order = {"name", "kind"},
    sort_unordered = true
})
if encode_err then return nil, encode_err end
-- name: test
-- kind: demo
-- alpha: 2
-- zebra: 1

-- Just sort all fields alphabetically
yaml.encode(entry, {sort_unordered = true})
-- alpha: 2
-- kind: demo
-- name: test
-- zebra: 1
```

The same ordering preference applies to nested mappings, including those inside lists. List elements keep their positions. Missing field names do not add keys. With `sort_unordered = true`, remaining keys use lexical order, so `x10` precedes `x2`.

**Returns:** `string, error`

## Decoding

### `decode`

Parse a YAML string into a Lua value:

```lua
-- Parse configuration
local config, err = yaml.decode([[
server:
  host: localhost
  port: 8080
features:
  - auth
  - logging
  - metrics
]])
if err then
    return nil, err
end

print(config.server.host)     -- "localhost"
print(config.server.port)     -- 8080
print(config.features[1])     -- "auth"

-- Also declare fs in modules when reading from a volume.
local fs = require("fs")
local volume, volume_err = fs.get("app:config")
if volume_err then return nil, volume_err end
local content, read_err = volume:readfile("config.yaml")
if read_err then return nil, read_err end
local settings, decode_err = yaml.decode(content)
if decode_err then return nil, decode_err end
-- Validate the application's expected shape before using settings.

-- Handle mixed types
local data, data_err = yaml.decode([[
name: test
count: 42
ratio: 3.14
enabled: true
tags:
  - lua
  - wippy
]])
if data_err then return nil, data_err end
print(type(data.count))    -- "number"
print(type(data.enabled))  -- "boolean"
print(type(data.tags))     -- "table"
```

| Parameter | Type | Description |
|-----------|------|-------------|
| `data` | string | YAML string to parse |

**Returns:** `any, error` — the value type depends on the YAML content

Check the error result first. A document containing `false` returns a boolean false with no error. Whitespace alone, comments alone and YAML null can all return nil with no error. A null mapping value can disappear during a round trip because a Lua nil cannot retain a field. Use an explicit application representation when the distinction between absent and null matters.

Quote identifiers such as `"007"` and dates such as `"2026-01-01"` to keep them as text. The corresponding unquoted examples decode to the number 7 and a Unix timestamp in seconds. The decoder reads the first document. A successful call does not validate a multi-document stream.

## Errors

| Condition | Kind | Retryable |
|-----------|------|-----------|
| Input not a table (encode) | `errors.INVALID` | no |
| Mixed sequence indices and mapping keys (encode) | `errors.INVALID` | no |
| Input not a string (decode) | `errors.INVALID` | no |
| Empty string (decode) | `errors.INVALID` | no |
| Invalid YAML syntax | `errors.INTERNAL` | no |

See [Error Handling](lua/core/errors.md) for working with errors.
