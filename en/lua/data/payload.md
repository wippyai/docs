---
title: "Payload Encoding"
description: "Convert data between formats including JSON, MessagePack, and binary. Handle typed payloads for inter-service communication and workflow data passing."
---

# Payload Encoding
<secondary-label ref="function"/>
<secondary-label ref="process"/>
<secondary-label ref="workflow"/>

Payloads carry typed values between functions, processes, services, and workflows. They can be inspected, extracted, or transcoded between supported formats.

This is an API reference with partial transport recipes. Values such as `p`, `input_data`, and the asynchronous target entry come from the surrounding application.

## Loading

`payload` is a global namespace and does not require `require()`.

```lua
payload.new(...)  -- direct access
```

## Format Constants

The following constants identify payload formats:

```lua
payload.format.JSON     -- "json/plain"
payload.format.YAML     -- "yaml/plain"
payload.format.STRING   -- "text/plain"
payload.format.BYTES    -- "application/octet-stream"
payload.format.MSGPACK  -- "application/msgpack"
payload.format.LUA      -- "lua/any"
payload.format.GOLANG   -- "golang/any"
payload.format.ERROR    -- "golang/error"
```

## Creating Payloads

Create a payload from a Lua value:

```lua
-- From table
local p = payload.new({
    user_id = 123,
    name = "Alice",
    roles = {"admin", "user"}
})

-- From string
local str_p = payload.new("Hello, World!")

-- From number
local num_p = payload.new(42.5)

-- From boolean
local bool_p = payload.new(true)

-- From nil
local nil_p = payload.new(nil)

-- From error
local err_p = payload.new(errors.new("something failed"))
```

| Parameter | Type | Description |
|-----------|------|-------------|
| `value` | any | Lua value (string, number, boolean, table, nil, or error) |

**Returns:** `Payload`

Wrapping a table keeps a reference to it. Later mutations are visible through `p:data()`. A string containing JSON also stays a Lua value. Transcoding that string to JSON encodes a string. To produce a JSON object, start with a table or explicitly decode and check the input first.

## Getting Format

Read the payload's format identifier:

```lua
local p = payload.new({name = "test"})
local format = p:get_format()  -- "lua/any"

local str_p = payload.new("hello")
local format2 = str_p:get_format()  -- "lua/any"

local err_p = payload.new(errors.new("failed"))
local format3 = err_p:get_format()  -- "golang/error"
```

**Returns:** `string` - one of `payload.format.*` constants

## Extracting Data

Extract the payload's Lua value, transcoding when needed:

```lua
local p = payload.new({
    items = {1, 2, 3},
    total = 100
})

local data, err = p:data()
if err then
    return nil, err
end

print(data.total)        -- 100
print(data.items[1])     -- 1
```

**Returns:** `any, error`

## Transcoding Payloads

Transcode a payload to another supported format:

```lua
local p = payload.new({
    name = "test",
    value = 123
})

-- Convert to JSON
local json_p, err = p:transcode(payload.format.JSON)
if err then
    return nil, err
end
print(json_p:get_format())  -- "json/plain"

-- Convert to MessagePack (compact binary)
local msgpack_p, err = p:transcode(payload.format.MSGPACK)
if err then
    return nil, err
end

-- Convert to YAML
local yaml_p, yaml_err = p:transcode(payload.format.YAML)
if yaml_err then
    return nil, yaml_err
end
```

| Parameter | Type | Description |
|-----------|------|-------------|
| `format` | string | Target format from `payload.format.*` |

**Returns:** `Payload, error`

The result is another payload. The original keeps its format. Use `get_format()` to inspect the representation and `data()` to obtain the Lua value. For a sink that requires JSON text, use [JSON encoding](lua/data/json.md) on the original value. Calling `json_p:data()` converts back to Lua.

A same-format conversion passes the underlying payload through without decoding it. For example, a received MessagePack payload can pass a conversion to `payload.format.MSGPACK` and still fail during extraction. Each MessagePack payload must contain exactly one value. Frame streams before handing individual values to the decoder.

## Unmarshalling

Decode a payload to a Lua value regardless of its source format:

```lua
local data, err = p:unmarshal()
if err then
    return nil, err
end
```

`unmarshal()` behaves like `data()`: both transcode non-Lua payloads to the Lua format and return the resulting Lua value. The only difference is that `unmarshal()` returns an error when the transcoded data is not a valid Lua value, whereas `data()` returns `nil`.

**Returns:** `any, error`

Check the error first. A successful extraction can yield `false` or `nil`. Check the application schema separately, even after `unmarshal()` succeeds.

## Async Results

For a native future, check completion before interpreting the cached result. While the call is pending, `future:result()` returns `nil, nil`. After completion, check the operation error first. The shape of a successful result depends on how many payloads the provider delivered.

| Delivered payloads | First value from `future:result()` |
|---|---|
| Zero | `nil` |
| One | One `Payload`, even if its data is a list, `false` or `nil` |
| Several | A Lua table of `Payload` objects in delivery order |

A registered `function.lua` exports its first return value. A string or Lua error in the second position signals failure. Other extra values do not become additional payloads. For example, `return items, "next"` reports an error and `return items, 2` loses the cursor. Return `{items = items, cursor = 2}` as one record to keep both fields. A Lua entry that returns nothing can still deliver a payload whose data is `nil`.

This example expects `app.process:compute` to return a record with a required `computed_value` field.

```lua
local funcs = require("funcs")

local future, err = funcs.async("app.process:compute", input_data)
if err then
    return nil, err
end

-- Wait for result
local ch = future:response()
local _, ok = ch:receive()
if not ok then
    return nil, errors.new("channel closed")
end

local result_payload, result_err = future:result()
if result_err then
    return nil, result_err
end
if result_payload == nil or type(result_payload) == "table" then
    return nil, errors.new("expected one compute payload")
end

-- Extract data from payload
local result, err = result_payload:data()
if err then
    return nil, err
end

if type(result) ~= "table" or result.computed_value == nil then
    return nil, errors.new("missing computed value")
end
print(result.computed_value)
```

## Errors

| Condition | Kind | Retryable |
|-----------|------|-----------|
| Transcoding failure | `errors.INTERNAL` | no |
| Invalid converted Lua value in `unmarshal()` | `errors.INTERNAL` | no |

Extraction and transcoding require an execution context. A missing context or a missing required transcoder raises a Lua error. With a transcoder installed, an unsupported conversion returns `nil, err`. An identifier such as `payload.format.ERROR` describes a representation without guaranteeing a conversion route.

See [Error Handling](lua/core/errors.md) for working with errors.
