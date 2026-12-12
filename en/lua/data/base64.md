---
title: "Base64 Encoding"
description: "Encode binary data to base64 strings and decode base64 back to binary. Uses standard base64 encoding per RFC 4648."
---

# Base64 Encoding
<secondary-label ref="function"/>
<secondary-label ref="process"/>
<secondary-label ref="workflow"/>
<secondary-label ref="encoding"/>

The `base64` module encodes strings and binary data using standard RFC 4648 Base64 and decodes them back to bytes.

This is an API reference. Output-only expressions show successful values; filesystem and transport examples check the optional second `error` return before consuming data. Names such as `username`, `password`, `encoded_image`, `encoded_json`, and `user_input` are application-supplied strings.

Base64 is an encoding, not encryption or authentication. Do not use it to conceal secrets or to verify that data has not been modified. Send Basic authentication credentials only over TLS and obtain them from application-owned secret storage rather than literals.

## Loading

```lua
local base64 = require("base64")
```

Add `base64` to the executable entry's `modules:` list before requiring it. Filesystem and JSON examples also require `fs` and `json` respectively.

## Encoding

### `encode`

Encodes a string, including binary data, as Base64.

```lua
-- Encode text
local encoded, err = base64.encode("Hello, World!")
if err then return nil, err end
print(encoded)  -- "SGVsbG8sIFdvcmxkIQ=="

-- Encode binary data (e.g., from file)
local fs = require("fs")
local vol, get_err = fs.get("app:data")
if get_err then return nil, get_err end
local image_data, read_err = vol:readfile("/photo.jpg")
if read_err then return nil, read_err end
local image_b64, encode_err = base64.encode(image_data)
if encode_err then return nil, encode_err end

-- Encode JSON for transport
local json = require("json")
local payload, json_err = json.encode({user = "alice", action = "login"})
if json_err then return nil, json_err end
local token_part, token_err = base64.encode(payload)
if token_err then return nil, token_err end

-- Encode credentials
local credentials, credentials_err = base64.encode(username .. ":" .. password)
if credentials_err then return nil, credentials_err end
local auth_header = "Basic " .. credentials
```

| Parameter | Type | Description |
|-----------|------|-------------|
| `data` | string | Data to encode (text or binary) |

**Returns:** `string, error` — an empty input returns an empty string

## Decoding

### `decode`

Decodes a Base64 string to its original bytes.

```lua
-- Decode text
local decoded, decode_err = base64.decode("SGVsbG8sIFdvcmxkIQ==")
if decode_err then return nil, decode_err end
print(decoded)  -- "Hello, World!"

-- Decode with error handling
local data, err = base64.decode(user_input)
if err then
    return nil, errors.new({message = "Invalid base64 data", kind = errors.INVALID, retryable = false})
end

-- Decode binary data
local image_data, err = base64.decode(encoded_image)
if err then
    return nil, err
end
local fs = require("fs")
local vol, get_err = fs.get("app:data")
if get_err then return nil, get_err end
local _, write_err = vol:writefile("/output.jpg", image_data)
if write_err then return nil, write_err end

-- Decode a base64-wrapped JSON document
local json = require("json")
local raw, envelope_err = base64.decode(encoded_json)
if envelope_err then return nil, envelope_err end
local doc, json_err = json.decode(raw)
if json_err then return nil, json_err end
```

Check the decoded document against the expected application schema before using it.

### Standard and canonical input

The decoder accepts the standard alphabet (`+` and `/`) with required padding. For example, `Zm9v` is complete, while `Zg` needs two padding characters. URL-safe `-` and `_` are invalid. The decoder ignores CR and LF. Spaces and tabs cause errors. A malformed suffix causes the entire call to return `nil, err`, even after a valid prefix.

For a protocol requiring one exact spelling, compare the original input with a fresh encoding. The decoder accepts both `Zh==` and `Zg==` as the byte `f` because it tolerates nonzero unused bits. Re-encoding produces `Zg==`.

```lua
local raw, err = base64.decode(user_input)
if err then return nil, err end
local canonical, encode_err = base64.encode(raw)
if encode_err then return nil, encode_err end
if canonical ~= user_input then
    return nil, errors.new({message = "Noncanonical Base64", kind = errors.INVALID, retryable = false})
end
```

| Parameter | Type | Description |
|-----------|------|-------------|
| `data` | string | Base64-encoded string |

**Returns:** `string, error` — an empty input returns an empty string

## Errors

| Condition | Kind | Retryable |
|-----------|------|-----------|
| Input not a string | `errors.INVALID` | no |
| Invalid base64 characters | `errors.INVALID` | no |
| Corrupted padding | `errors.INVALID` | no |

See [Error Handling](lua/core/errors.md) for working with errors.
