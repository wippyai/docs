---
title: "Future"
description: "비동기 작업 결과. Future는 funcs.async() 및 계약 비동기 호출에서 반환됩니다."
---

# Future
<secondary-label ref="function"/>
<secondary-label ref="process"/>

Future는 asynchronous operation result를 나타냅니다. `funcs.async()`와 asynchronous contract call이 반환합니다. 이 페이지는 API reference이며 pattern의 target ID와 argument는 application-defined입니다.

## 로딩

로드 가능한 모듈이 아닙니다. Future는 비동기 작업에서 생성됩니다:

```lua
local funcs = require("funcs")
local future, err = funcs.async("app.compute:task", data)
if err then
    return nil, err
end
```

## 응답 채널

response channel로 completion을 기다린 다음 future에서 cached result를 읽습니다.

```lua
local ch = future:response()
local _, open = ch:receive()
if not open then
    return nil, errors.new("future response channel closed")
end

local payload, err = future:result()
if err then
    return nil, err
end
local result, data_err = payload:data()
if data_err then return nil, data_err end
```

`channel()`은 `response()`의 별칭입니다.

channel value는 operation payload, payload table 또는 error입니다. channel이 ready된 뒤 `result()`를 호출하면 consistent success/error interface를 제공하며 channel이 drain된 뒤에도 cached value를 반환합니다.

## 완료 확인

future가 완료되었는지 논블로킹 확인:

```lua
if future:is_complete() then
    local result, err = future:result()
end
```

## 취소 확인

future가 provider에 의해 canceled로 표시되었는지 확인합니다.

```lua
if future:is_canceled() then
    print("Operation was canceled")
end
```

## 결과 가져오기

캐시된 결과 가져오기 (논블로킹):

```lua
local val, err = future:result()
```

**반환:**
- 완료되지 않음: `nil, nil`
- 취소됨: `nil, error` (종류 `CANCELED`)
- 에러: `nil, error`
- 성공: `Payload, nil` 또는 `table, nil` (다중 페이로드)

## 에러 가져오기

future가 실패했으면 에러 가져오기:

```lua
local err, has_error = future:error()
if has_error then
    print("Failed:", err:message())
end
```

**반환:** `error, boolean`

오류는 작업의 종류와 재시도 가능 여부를 유지합니다. 종류가 없는 오류는 `INTERNAL`로 보고됩니다.

## 취소

asynchronous operation의 cancellation을 best-effort로 요청합니다.

```lua
local canceled, err = future:cancel()
```

**반환:** `boolean, error`

이미 진행 중이면 작업이 여전히 완료될 수 있습니다.

**반환:** `boolean, error`

## 타임아웃 패턴

```lua
local time = require("time")

local future, err = funcs.async("app.compute:slow", data)
if err then
    return nil, err
end

local timeout, err = time.after("5s")
if err then
    return nil, err
end

local r = channel.select {
    future:channel():case_receive(),
    timeout:case_receive()
}

if r.channel == timeout then
    future:cancel()
    return nil, errors.new({ kind = errors.TIMEOUT, message = "Operation timed out" })
end

local payload, result_err = future:result()
if result_err then
    return nil, result_err
end
local value, data_err = payload:data()
if data_err then return nil, data_err end
return value
```

## 먼저 완료되는 것

```lua
local f1, err = funcs.async("app.cache:get", key)
if err then
    return nil, err
end
local f2, err = funcs.async("app.db:get", key)
if err then
    return nil, err
end

local ch1 = f1:channel()
local ch2 = f2:channel()

local r = channel.select {
    ch1:case_receive(),
    ch2:case_receive()
}

-- The slower operation may still complete; this caller ignores its result.
local winner
if r.channel == ch1 then
    winner = f1
else
    winner = f2
end

local payload, result_err = winner:result()
if result_err then
    return nil, result_err
end
local value, data_err = payload:data()
if data_err then return nil, data_err end
return value
```

## 에러

| 조건 | 종류 |
|------|------|
| 작업 취소됨 | `CANCELED` |
| 비동기 작업 실패 | 작업의 종류 |
