---
title: "Metrics & Telemetry"
description: "Record application metrics using counters, gauges, and histograms."
---

# Metrics & Telemetry
<secondary-label ref="function"/>
<secondary-label ref="process"/>
<secondary-label ref="io"/>

The `metrics` module records application counters, gauges, and histogram observations.

This is an API reference. The snippets show one observation at a time and propagate collector errors.

Every function returns `true, nil` after passing the observation to the active collector. If the execution context has no collector, it returns `nil` and a non-retryable `errors.INTERNAL` error.

Labels are optional. Only entries with both a string key and a string value are recorded; other entries are silently ignored. A non-table labels argument is treated as if no labels were supplied.

Metric names are forwarded without local validation. Keep one metric type, unit and set of label keys per name. Use bounded values such as `stage = "parse"` rather than individual request IDs. A numeric label like `status = 200` is dropped. Use an explicit string such as `status = "200"` if that dimension is part of the metric.

The standard collector exports asynchronously. It can drop observations when its queue is full or closed. Exporter errors do not reach the Lua caller. Use an independent check at the exporter when delivery matters.

## Loading

```lua
local metrics = require("metrics")
```

## Counters

### `metrics.counter_inc`

Increment a counter by one.

```lua
local recorded, err = metrics.counter_inc("requests_total", {method = "POST"})
if err then return nil, err end
return recorded
```

| Parameter | Type | Description |
|-----------|------|-------------|
| `name` | string | Metric name |
| `labels` | table? | Label key-value pairs |

**Returns:** `boolean, error`

### `metrics.counter_add`

Add a value to a counter.

```lua
local recorded, err = metrics.counter_add("bytes_total", 1024, {direction = "out"})
if err then return nil, err end
return recorded
```

| Parameter | Type | Description |
|-----------|------|-------------|
| `name` | string | Metric name |
| `value` | number | Value to add |
| `labels` | table? | Label key-value pairs |

**Returns:** `boolean, error`

The Lua binding forwards the numeric delta. For a cumulative counter use finite, nonnegative increments. The Prometheus exporter rejects negative and nonfinite counter deltas. For a quantity that can decrease, use a gauge.

## Gauges

### `metrics.gauge_set`

Set a gauge to the current value. Setting 12 twice leaves the value at 12. Use the same label values when incrementing or decrementing that series.

```lua
local recorded, err = metrics.gauge_set("queue_depth", 42, {queue = "emails"})
if err then return nil, err end
return recorded
```

| Parameter | Type | Description |
|-----------|------|-------------|
| `name` | string | Metric name |
| `value` | number | Current value |
| `labels` | table? | Label key-value pairs |

**Returns:** `boolean, error`

### `metrics.gauge_inc`

Increment a gauge by one.

```lua
local recorded, err = metrics.gauge_inc("connections", {pool = "db"})
if err then return nil, err end
return recorded
```

| Parameter | Type | Description |
|-----------|------|-------------|
| `name` | string | Metric name |
| `labels` | table? | Label key-value pairs |

**Returns:** `boolean, error`

### `metrics.gauge_dec`

Decrement a gauge by one.

```lua
local recorded, err = metrics.gauge_dec("connections", {pool = "db"})
if err then return nil, err end
return recorded
```

| Parameter | Type | Description |
|-----------|------|-------------|
| `name` | string | Metric name |
| `labels` | table? | Label key-value pairs |

**Returns:** `boolean, error`

## Histograms

### `metrics.histogram`

Record a single sample in the unit named by the metric. For example, record 123 milliseconds as 0.123 seconds for `duration_seconds`. Percentiles are computed downstream.

```lua
local recorded, err = metrics.histogram("duration_seconds", 0.123, {method = "GET"})
if err then return nil, err end
return recorded
```

| Parameter | Type | Description |
|-----------|------|-------------|
| `name` | string | Metric name |
| `value` | number | Observed value |
| `labels` | table? | Label key-value pairs |

**Returns:** `boolean, error`

## Errors

| Condition | Kind | Retryable |
|-----------|------|-----------|
| Collector not available | `errors.INTERNAL` | no |

Invalid name or value types raise Lua argument errors instead of returning structured errors.

See [Error Handling](lua/core/errors.md) for working with errors.
