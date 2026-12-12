---
title: "UUID Generation"
description: "Generate universally unique identifiers. Adapted for workflows - random UUIDs return consistent values on replay."
---

# UUID Generation
<secondary-label ref="function"/>
<secondary-label ref="process"/>
<secondary-label ref="workflow"/>

The `uuid` module generates, validates, inspects, parses, and formats UUIDs. In deterministic workflows, v1, v4, and v7 generation runs as a recorded side effect and returns the recorded value during replay. Namespace-based v3 and v5 generation is deterministic and runs directly.

This page is an API reference of isolated calls. Values such as `namespace`, `name`, `input`, and `id` come from the surrounding application. Capture and handle the second `error` return before consuming generated, parsed, inspected, or formatted results. UUIDs are identifiers, not bearer credentials; do not use any UUID version as an authentication token or secret.

## Loading

```lua
local uuid = require("uuid")
```

## Nondeterministic UUIDs

### Version 1

Time-based UUID with timestamp and node ID.

Version 1 exposes its creation time and node identifier. Avoid it where those details are sensitive; prefer v4 when only an opaque identifier is needed.

```lua
local id, err = uuid.v1()
```

**Returns:** `string, error`

### Version 4

Random UUID.

```lua
local id, err = uuid.v4()
```

**Returns:** `string, error`

### Version 7

A time-ordered UUID that encodes its creation time for chronological indexing. Do not rely on it as a strictly monotonic sequence, especially for values generated within the same timestamp interval.

```lua
local id, err = uuid.v7()
```

**Returns:** `string, error`

## Deterministic UUIDs

### Version 3

Deterministic UUID from namespace and name using MD5.

```lua
local id, err = uuid.v3(namespace, name)
```

| Parameter | Type | Description |
|-----------|------|-------------|
| `namespace` | string | Valid UUID string |
| `name` | string | Value to hash |

**Returns:** `string, error`

### Version 5

Deterministic UUID from namespace and name using SHA-1.

```lua
local NS_URL = "6ba7b811-9dad-11d1-80b4-00c04fd430c8"
local id, err = uuid.v5(NS_URL, "https://example.com/resource")
if err then
    return nil, err
end
```

| Parameter | Type | Description |
|-----------|------|-------------|
| `namespace` | string | Valid UUID string |
| `name` | string | Value to hash |

**Returns:** `string, error`

## Inspection

UUID inputs accept the standard hyphenated form, 32 hexadecimal digits, the standard form enclosed in braces, or a UUID URN. Hexadecimal letters may be uppercase or lowercase. For example, `550E8400E29B41D4A716446655440000` and `urn:uuid:550e8400-e29b-41d4-a716-446655440000` identify the same value.

Use `uuid.validate` to check syntax. If a field requires canonical lowercase hyphenated text, compare the original input with the successful result of `uuid.format(input)`. Check any required version or variant separately.

### `validate`

```lua
local valid = uuid.validate(input)
```

| Parameter | Type | Description |
|-----------|------|-------------|
| `input` | any | Value to check |

**Returns:** `boolean, nil`. Non-string and malformed inputs return `false`; validation does not raise a structured error.

### `version`

```lua
local ver, err = uuid.version(id)
```

| Parameter | Type | Description |
|-----------|------|-------------|
| `uuid` | string | Valid UUID string |

**Returns:** `integer, error`

### `variant`

```lua
local var, err = uuid.variant(id)
```

| Parameter | Type | Description |
|-----------|------|-------------|
| `uuid` | string | Valid UUID string |

**Returns:** `string, error` (RFC4122, Reserved, Microsoft, or Future)

### `parse`

```lua
local info, err = uuid.parse(id)
```

| Parameter | Type | Description |
|-----------|------|-------------|
| `uuid` | string | Valid UUID string |

**Returns:** `table, error`

Returned table fields:
- `version` (integer): version encoded in the input. Inspection also works for versions without a generator in this module.
- `variant` (string): RFC4122, Reserved, Microsoft, or Future
- `timestamp` (integer): whole Unix seconds (v1 and v7 only). The v7 field omits subsecond precision.
- `node` (string): 6 raw node ID bytes (v1 only)

### `format`

The default `standard` output uses lowercase hexadecimal digits with hyphens. The `simple` form removes the hyphens and `urn` prefixes the standard form with `urn:uuid:`. Omit the selector or pass `nil` for the default. Unsupported selectors return `nil, error`.

```lua
local formatted, err = uuid.format(id, "standard")
local formatted, err = uuid.format(id, "simple")
local formatted, err = uuid.format(id, "urn")
```

| Parameter | Type | Description |
|-----------|------|-------------|
| `uuid` | string | Valid UUID string |
| `format` | string? | standard (default), simple, or urn |

**Returns:** `string, error`

## Errors

| Condition | Kind | Retryable |
|-----------|------|-----------|
| Invalid input type (except `validate`) | `errors.INVALID` | no |
| Invalid UUID format (except `validate`) | `errors.INVALID` | no |
| Unsupported format type | `errors.INVALID` | no |
| Generation failed | `errors.INTERNAL` | no |

See [Error Handling](lua/core/errors.md) for working with errors.
