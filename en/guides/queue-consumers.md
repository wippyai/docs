---
title: "Queue Consumers"
description: "Configure queue consumers, worker pools, acknowledgments, shutdown behavior, and the in-memory driver."
---

# Queue Consumers

Queue consumers deliver messages from a queue to function handlers through a configurable worker pool.

## Overview

```mermaid
flowchart LR
    subgraph Consumer
        QD[Queue Driver] --> DC[Delivery Channel<br/>prefetch=10]
        DC --> WP[Worker Pool<br/>concurrency]
        WP --> FH[Function Handler]
        FH --> AN[Ack/Nack]
    end
```

## Configuration

| Option | Default | Max | Description |
|--------|---------|-----|-------------|
| `queue` | Required | - | Queue registry ID |
| `func` | Required | - | Handler function registry ID |
| `concurrency` | 1 | 1000 | Worker count |
| `prefetch` | 10 | 10000 | Message buffer size |
| `auto_ack` | false | - | Driver-level auto-ack (AMQP `Consume` autoAck; ignored by the memory driver) |
| `driver_options` | `{}` | - | Driver-specific consumer options |

## Entry Definition

```yaml
- name: order_consumer
  kind: queue.consumer
  queue: app:orders
  func: app:process_order
  concurrency: 5
  prefetch: 20
  lifecycle:
    auto_start: true
    requires:
      - app:orders
```

## Handler Function

The handler function receives the body after the queue's codec decodes it. Use `queue.message()` to access the current delivery and its metadata:

```lua
-- process_order.lua
local queue = require("queue")
local logger = require("logger")

local function main(order)
    local msg, msg_err = queue.message()
    if msg_err then
        return nil, msg_err
    end

    logger:info("processing order", {
        message_id = msg:id(),
        order_id = order.id
    })

    return {processed = true, order_id = order.id}
end

return {main = main}
```

```yaml
- name: process_order
  kind: function.lua
  source: file://process_order.lua
  method: main
  modules:
    - queue
    - logger
```

## Acknowledgment

Unless the handler explicitly settles the delivery, the consumer uses the function invocation result:

| Handler outcome | Action | Effect |
|-----------------|--------|--------|
| Completes without an invocation error | Ack | Message removed from queue |
| Returns or raises an invocation error | Nack | Redelivery is driver-dependent |

Ordinary return values, including `false`, do not select acknowledgment behavior. Call `msg:ack()` or `msg:nack()` to settle explicitly. Settlement is single-shot: the first settlement wins. With AMQP `auto_ack: true`, the broker acknowledges on delivery, so a later handler failure cannot cause broker redelivery.

The handler can settle the message itself with `queue.message()` and `msg:ack()` / `msg:nack()`; the consumer then skips its own ack/nack.

## Worker Pool

- Workers run as concurrent goroutines.
- Each worker processes one message at a time.
- Workers pull from a shared delivery channel. The next idle worker receives the next message, without guaranteed ordering or rotation across workers.
- The prefetch buffer allows the driver to deliver messages ahead of processing.

### Choosing concurrency and prefetch

With `concurrency: 3` and `prefetch: 10`, up to three handlers run at once and one shared buffer can hold ten waiting deliveries. Drivers and brokers may impose additional limits. Increasing the buffer can absorb a short burst. It cannot increase the sustained throughput of a saturated dependency.

Nonpositive values select the defaults of one worker and ten buffer slots. Values above 1,000 workers or 10,000 slots fail configuration validation.

| Driver | Effect of consumer prefetch |
| --- | --- |
| Memory | Sets the shared consumer buffer. The driver queue has its own `max_length` |
| AMQP | Also sets channel QoS for unacknowledged deliveries. With manual acknowledgment, active and waiting deliveries can share the same credit limit |
| SQS | Also sets the requested receive batch size, capped at ten. Time spent waiting in the buffer uses part of the visibility timeout |

## Graceful Shutdown

Stopping a consumer requests cancellation of the driver attachment and worker contexts. A handler that ignores cancellation can outlive the stop deadline. Do not assume the buffer drains or that cancellation rolls back an effect.

The service status channel closes on timeout as well as on successful shutdown. A timeout means the caller stopped waiting. A later stop request can wait for the same workers with a fresh deadline. The same consumer instance cannot start another run until its workers finish and the attachment cancellation callback returns.

Before replacing a timed-out worker, reconcile unfinished commands by their application keys. Choose backend settings and idempotency rules that tolerate a delivery being seen again.

## Queue Declaration

```yaml
# Queue driver (memory for dev/test)
- name: queue_driver
  kind: queue.driver.memory
  lifecycle:
    auto_start: true

# Queue definition
- name: orders
  kind: queue.queue
  driver: app:queue_driver
  queue_name: orders        # Override name (default: entry name)
  codec: json/plain         # Payload codec (optional; json/plain is the default)
  dead_letter:              # Accepted configuration; not enforced by built-in drivers
    queue: app:dlq
    max_attempts: 5
  driver_options:
    memory:
      max_length: 10000     # Memory driver: bounded queue size
```

| Field | Description |
|-------|-------------|
| `queue_name` | Override queue name (default: entry ID name) |
| `codec` | Payload codec name |
| `dead_letter.queue` | Registry ID accepted for a dead-letter queue; not enforced by built-in drivers |
| `dead_letter.max_attempts` | Attempt count accepted in configuration; not enforced by built-in drivers |
| `driver_options` | Driver-specific settings keyed by driver name |

<note>
No built-in driver currently counts attempts or routes messages from the `dead_letter` block. The runtime does not translate that block into AMQP queue arguments, and ordinary AMQP consumer failures request requeue. Broker-side dead-lettering must therefore be configured and triggered outside this block. The memory driver does not route to a DLQ.
</note>

## Memory Driver

The built-in in-memory driver is intended for development and testing:

- Its kind is `queue.driver.memory`.
- Messages are stored in memory.
- Nack attempts to re-enqueue a cloned message at the end of the queue; that attempt can fail when the bounded queue is full.
- Messages do not persist across restarts.

## See Also

- [Message Queue](lua/storage/queue.md) — Queue module reference
- [Queue Configuration](system/queue.md) — Queue drivers and entry definitions
- [Supervision](guides/supervision.md) — Consumer lifecycle
- [Process Management](lua/core/process.md) — Process spawning and communication
