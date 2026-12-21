---
title: "Очередь сообщений"
description: "Публикация и потребление сообщений из распределённых очередей. Поддержка нескольких бэкендов, включая RabbitMQ и другие AMQP-совместимые брокеры."
---

# Очередь сообщений
<secondary-label ref="function"/>
<secondary-label ref="process"/>
<secondary-label ref="io"/>
<secondary-label ref="permissions"/>

Публикация и потребление сообщений из распределённых очередей. Поддержка нескольких бэкендов, включая RabbitMQ и другие AMQP-совместимые брокеры.

Настройку очередей см. в [Queue](system/queue.md).

## Загрузка

```lua
local queue = require("queue")
```

## Публикация сообщений

Отправка сообщений в очередь по ID:

```lua
local ok, err = queue.publish("app:tasks", {
    action = "send_email",
    user_id = 456,
    template = "welcome"
})
if err then
    return nil, err
end
```

| Параметр | Тип | Описание |
|----------|-----|----------|
| `queue_id` | string | Идентификатор очереди (формат: "namespace:name") |
| `data` | any | Данные сообщения (таблицы, строки, числа, булевы) |
| `headers` | table | Опциональные заголовки сообщения |

**Возвращает:** `boolean, error`

### Заголовки сообщений

Заголовки обеспечивают маршрутизацию, приоритезацию и трассировку:

```lua
queue.publish("app:notifications", {
    type = "order_shipped",
    order_id = order.id
}, {
    priority = "high",
    correlation_id = request_id
})
```

## Доступ к контексту доставки

В консьюмере очереди доступ к текущему сообщению:

```lua
local msg, err = queue.message()
if err then
    return nil, err
end

local msg_id = msg:id()
local priority = msg:header("priority")
local all_headers = msg:headers()
```

**Возвращает:** `Message, error`

Доступен только при обработке сообщений в контексте консьюмера.

## Методы Message

| Метод | Возвращает | Описание |
|-------|------------|----------|
| `id()` | `string, error` | Уникальный идентификатор сообщения |
| `header(key)` | `string, error` | Одно значение заголовка строкой (nil если отсутствует) |
| `headers()` | `table, error` | Все заголовки сообщения |
| `ack()` | `boolean, error` | Подтвердить обработку (single-shot) |
| `nack()` | `boolean, error` | Сообщить о сбое для повторной доставки или dead-letter (single-shot) |

Runtime автоматически выполняет ack при успехе обработчика и nack при ошибке. Вызывайте `ack`/`nack` только для раннего завершения.

## Информация об очереди

```lua
local stats, err = queue.info("app:tasks")
-- stats может содержать: message_count, consumer_count, ready (зависит от драйвера)
```

**Возвращает:** `table, error`

## Паттерн консьюмера

Запись `queue.consumer` связывает очередь с функцией-обработчиком (указанной в `func`). Обработчик получает payload сообщения напрямую:

```yaml
entries:
  - kind: queue.consumer
    name: email_worker
    queue: app:emails
    func: app:email_handler
```

```lua
local queue = require("queue")
local logger = require("logger")

local function main(payload)
    local msg, msg_err = queue.message()
    if msg_err then return nil, msg_err end

    local message_id, id_err = msg:id()
    if id_err then return nil, id_err end

    logger:info("Processing", {
        message_id = message_id,
        to = payload.to
    })

    local ok, send_err = deliver_email(payload)
    if send_err then return nil, send_err end
    return ok
end

return {main = main}
```

## Разрешения

Операции очереди подчиняются вычислению политики безопасности.

| Действие | Ресурс | Описание |
|----------|--------|----------|
| `queue.publish` | - | Общее разрешение на публикацию сообщений |
| `queue.publish.queue` | ID очереди | Публикация в конкретную очередь |

Проверяются оба разрешения: сначала общее, затем для конкретной очереди.

## Ошибки

| Условие | Kind | Повторяемо |
|---------|------|------------|
| Пустой ID очереди | `errors.INVALID` | нет |
| Пустые данные сообщения | `errors.INVALID` | нет |
| Нет контекста доставки | `errors.INVALID` | нет |
| Публикация не разрешена | `errors.PERMISSION_DENIED` | нет |
| Ошибка публикации | `errors.INTERNAL` | нет |

См. [Обработка ошибок](lua/core/errors.md) для работы с ошибками.

## См. также

- [Настройка очередей](system/queue.md) — драйверы очередей и определения точек входа
- [Руководство по консьюмерам](guides/queue-consumers.md) — паттерны консьюмеров и пулы воркеров
- [Управление процессами](lua/core/process.md) — создание процессов и коммуникация
- [Каналы](lua/core/channel.md) — паттерны межпроцессной коммуникации
- [Функции](lua/core/funcs.md) — асинхронный вызов функций
