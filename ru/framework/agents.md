---
title: "Агенты"
description: "Модуль wippy/agent предоставляет фреймворк для создания AI-агентов с поддержкой инструментов, потоковой передачи, делегирования, трейтов и памяти.…"
---

# Агенты

Модуль `wippy/agent` предоставляет фреймворк для создания AI-агентов с поддержкой инструментов, потоковой передачи, делегирования, трейтов и памяти. Агенты определяются декларативно и выполняются через паттерн контекст/раннер.

## Настройка

Добавьте модуль в проект:

```bash
wippy add wippy/agent
wippy install
```

Модуль агентов требует `wippy/llm` и хост процессов. Объявите обе зависимости:

```yaml
version: "1.0"
namespace: app

entries:
  - name: os_env
    kind: env.storage.os

  - name: processes
    kind: process.host
    lifecycle:
      auto_start: true

  - name: dep.llm
    kind: ns.dependency
    component: wippy/llm
    version: "*"
    parameters:
      - name: env_storage
        value: app:os_env
      - name: process_host
        value: app:processes

  - name: dep.agent
    kind: ns.dependency
    component: wippy/agent
    version: "*"
    parameters:
      - name: process_host
        value: app:processes
```

## Определение агентов

Агенты -- это записи реестра с `meta.type: agent.gen1`:

```yaml
entries:
  - name: assistant
    kind: registry.entry
    meta:
      type: agent.gen1
      name: assistant
      title: Assistant
      comment: A helpful chat assistant
    prompt: |
      You are a helpful assistant. Be concise and direct.
      Answer questions clearly.
    model: gpt-4o
    max_tokens: 1024
    temperature: 0.7
```

### Поля агента

| Поле | Тип | Описание |
|------|-----|----------|
| `meta.type` | string | Должен быть `agent.gen1` |
| `meta.name` | string | Идентификатор агента |
| `prompt` | string | Системный промпт |
| `model` | string | Имя модели или класс |
| `max_tokens` | number | Максимальное количество выходных токенов (по умолчанию `512`) |
| `temperature` | number | Температура сэмплирования (по умолчанию `0`; диапазон зависит от провайдера) |
| `thinking_effort` | number | Передаётся модели только при `> 0` (шкала определяется провайдером) |
| `thinking_display` | string | Запрашиваемый вывод провайдера: `summarized`, `omitted` или `updates` |
| `tools` | array | Идентификаторы инструментов в реестре |
| `traits` | array | Ссылки на трейты |
| `delegates` | array | Ссылки на агентов-делегатов |
| `memory` | array | Статические элементы памяти (строки) |
| `memory_contract` | table | Конфигурация динамической памяти |

### Рассуждения провайдера

В `wippy/agent` 0.5.18 задайте `thinking_display` в `data` записи агента в реестре. Обнаружение и компиляция сохраняют значение. Исполнитель передаёт его в параметры вызова LLM вместе с `thinking_effort`. Строка в `agent_options.thinking_display` заменяет значение реестра. Без значения наследуются параметры маршрута модели.

`thinking_display` запрашивает форму вывода провайдера. Он не заменяет `thinking_effort` и не даёт Session разрешение на показ. Провайдер определяет, что вернуть. См. [соответствия провайдеров LLM](./llm.md#provider-thinking) и [пределы показа и проверку Session](./sessions.md).

Политики проверки охватывают `session.details.read` для `session:<id>`. Session передаёт `part`, `agent_id`, `tool_id` и `viewer_is_owner` из аутентифицированного запроса и сохранённой строки. У части рассуждений нет `tool_id`; отсутствующие ID являются отсутствующими полями (`nexists`). Отказ или ошибка проверки снижает только эту часть до `none`. Разрешение не повышает уровень и не даёт доступ к сессии. См. [аргументы проверки](./sessions.md#viewer-check).

## Контекст агента

Контекст агента -- это основная точка входа. Создайте контекст, при необходимости настройте его, затем загрузите агента:

```yaml
imports:
  agent_context: wippy.agent:context
```

```lua
local agent_context = require("agent_context")

local ctx = agent_context.new()
local runner, err = ctx:load_agent("app:assistant")
if err then
    error("Failed to load agent: " .. tostring(err))
end
```

### Методы контекста

| Метод | Описание |
|-------|----------|
| `agent_context.new(options?)` | Создать новый контекст |
| `:add_tools(specs)` | Добавить инструменты во время выполнения |
| `:add_delegates(specs)` | Добавить агентов-делегатов |
| `:configure_delegate_tools(config)` | Настроить, как делегаты предоставляются в виде инструментов |
| `:set_memory_contract(config)` | Настроить динамическую память |
| `:set_context_merger(fn)` | Задать функцию для объединения обновлений контекста выполнения |
| `:update_context(updates)` | Обновить контекст выполнения |
| `:load_agent(spec_or_id, options?)` | Загрузить и скомпилировать агента, возвращает раннер |
| `:switch_to_agent(id, options?)` | Переключиться на другого агента, возвращает `(boolean, string?)` |
| `:switch_to_model(name)` | Изменить модель текущего агента, возвращает `(boolean, string?)` |
| `:get_current_agent()` | Получить текущий раннер |
| `:get_config()` | Вернуть сводку по конфигурации контекста |

### Параметры контекста

```lua
local ctx = agent_context.new({
    context = { session_id = "abc", user_id = "u1" },
    delegate_tools = { enabled = true },
    enable_cache = true,
})
```

| Параметр | Описание |
|----------|----------|
| `context` | Базовый контекст выполнения, передаваемый инструментам и делегатам |
| `delegate_tools` | Конфигурация делегатов по умолчанию (переопределяется через `configure_delegate_tools`) |
| `enable_cache` | Включить маркеры кэша промптов (модели Claude). По умолчанию `true`. |

### Загрузка по встроенной спецификации

Загрузите агента без записи в реестре:

```lua
local runner, err = ctx:load_agent({
    id = "inline-agent",
    name = "helper",
    prompt = "You are a helpful assistant.",
    model = "gpt-4o",
    max_tokens = 1024,
    tools = { "app.tools:search" },
})
```

## Выполнение шагов

Раннер выполняет один шаг рассуждения. Передайте построитель промптов с диалогом:

```lua
local prompt = require("prompt")

local conversation = prompt.new()
conversation:add_user("What is the capital of France?")

local response, err = runner:step(conversation)
if err then
    error(tostring(err))
end

print(response.result)
```

### Параметры шага

```lua
local response, err = runner:step(conversation, {
    context = { session_id = "abc" },
    stream_target = { reply_to = process.pid(), topic = "stream" },
    tool_call = "auto",
})
```

| Параметр | Тип | Описание |
|----------|-----|----------|
| `context` | table | Контекст выполнения, объединяемый с контекстом агента |
| `stream_target` | table | Потоковая передача: `{ reply_to, topic }` |
| `tool_call` | string | `"auto"`, `"any"`, `"none"` или имя инструмента |

### Ответ шага

| Поле | Тип | Описание |
|------|-----|----------|
| `result` | string | Сгенерированный текст |
| `tokens` | table | Использование токенов |
| `finish_reason` | string | Причина остановки |
| `tool_calls` | table? | Вызовы инструментов для выполнения |
| `delegate_calls` | table? | Вызовы делегатов |

### Статистика раннера

```lua
local stats = runner:get_stats()
-- stats.id, stats.name, stats.total_tokens
```

## Определение инструментов

Инструменты -- это записи `function.lua` с `meta.type: tool`. Определяйте их в отдельном `_index.yaml`:

```yaml
version: "1.0"
namespace: app.tools

entries:
  - name: calculate
    kind: function.lua
    meta:
      type: tool
      title: Calculate
      input_schema: |
        {
          "type": "object",
          "properties": {
            "expression": {
              "type": "string",
              "description": "Math expression to evaluate"
            }
          },
          "required": ["expression"],
          "additionalProperties": false
        }
      llm_alias: calculate
      llm_description: Evaluate a mathematical expression.
    source: file://calculate.lua
    modules: [expr]
    method: handler
```

```lua
local expr = require("expr")

local function handler(args)
    local result, err = expr.eval(args.expression)
    if err then
        return { error = tostring(err) }
    end
    return { result = result }
end

return { handler = handler }
```

### Метаданные инструмента

| Поле | Тип | Описание |
|------|-----|----------|
| `meta.type` | string | Должен быть `tool` |
| `meta.input_schema` | string/table | JSON Schema для аргументов инструмента |
| `meta.llm_alias` | string | Имя, видимое для LLM |
| `meta.llm_description` | string | Описание, видимое для LLM |
| `meta.exclusive` | boolean | Если true, отменяет параллельные вызовы инструментов |
| `meta.display` | table | Ограничивает видимые подробности инструмента. |
| `meta.private` | boolean | `true` скрывает вызов от клиентов. |
| `meta.approval` | string/table/boolean | Задаёт тип согласования инструмента. |

### Показ подробностей инструментов :id=tool-detail-display

Session 0.8.0 ограничивает показ клиентам через `meta.display`. Задайте для `arguments`, `result`, `error` и `timing` значения `none`, `summary` или `full`. Ограничения приложения, агента и сессии продолжают действовать. Отмечайте свойства входной схемы как `writeOnly: true`. Для явных масок JSON Pointer используйте `meta.display.sensitive.arguments` и `meta.display.sensitive.result`.

```yaml
meta:
  type: tool
  display:
    arguments: full
    result: full
    error: none
    timing: summary
    sensitive:
      arguments: ["/customer/email"]
      result: ["/access_token"]
  input_schema: |
    {"type":"object","properties":{"api_key":{"type":"string","writeOnly":true},"customer":{"type":"object","properties":{"email":{"type":"string"}}}}}
```

Session заменяет каждое отмеченное значение на `[hidden: sensitive]` и сохраняет ключ. Маскирование выполняется до сводок, предварительных просмотров, карточек и полных значений. Чувствительные пути результата также маскируют структурированные ошибки. Пустой указатель маскирует всё значение. Используйте `~0` для тильды и `~1` для косой черты. Неверные маски скрывают затронутую часть. Автоматического поиска секретов по именам или шаблонам нет.

Session не проверяет аргументы по схеме перед отправкой на выполнение. Каждый инструмент должен проверять собственный ввод. Маски показа не меняют хранилище и контекст модели. См. [уровни и поля REST Session](./sessions.md).

### Правила согласования Release 1

Используйте `wippy.session.traits:tool_approval` с `require: marked`, `all` или `all_strict`. При активном согласовании `marked` запрашивает решение для отмеченных публичных инструментов. `all` и `all_strict` запрашивают решение для публичных вызовов и делегирования. Неотмеченные приватные инструменты работают незаметно при `marked` и `all`. `all_strict` запрещает их.

У неотмеченного инструмента `meta.approval` отсутствует или равно `false`. `required` и `true` требуют штатного согласования. `tool_asks_user` использует собственный интерфейс. Некорректные значения согласования считаются `required` и дают предупреждение. Форма `approval: { required: true, approve_all: true }` может предложить согласование этого инструмента, даже если агент задал `approve_all: "off"`.

Приватный инструмент с `approval: required` не может показать штатную карточку. Session скрывает его до отправки на выполнение. Заблокированный вызов не выполняется. Повторный заблокированный вызов завершает ход общим сообщением. Уберите требование согласования либо сделайте инструмент публичным и ограничьте показ подробностей. Диагностика конфигурации также выполняется при запуске узла и использует общий лимит частоты.

Используйте `approval: tool_asks_user` для публичного или приватного инструмента, который запрашивает согласие в собственном интерфейсе. Значение работает во всех режимах без штатной карточки и разрешения Approve all. Автор инструмента должен реализовать согласие. Обычному инструменту нужна смонтированная поверхность согласования в соединении самого хода. Инструменту Attention нужна объявленная группа интерфейса. Session снова проверяет доступность при запуске выполнения.

Agent 0.5.17 отмечает приватные инструменты Attention `ui_action_confirm`, `ui_action_select` и `ui_action_capture_visual` как `approval: tool_asks_user`. При активном согласовании им нужна Session 0.8.0. Session 0.7.x показывает карточку. Чтение Attention, управление контекстом и подсветка остаются приватными и неотмеченными, поэтому `all_strict` исключает их. Чтение или действие интерфейса Attention, завершённое как недоступное, возвращает ошибку инструмента `UI action unavailable: <reason>`.

Удаление трейта согласования через наложение `_control` инструмента или смену агента отключает штатное согласование до возврата трейта. Сохранённые требования удерживают более строгий порядок `marked < all < all_strict` и снова применяются при его возврате. Approve all охватывает только подходящие публичные вызовы. `approval: { required: true, approve_all: false }` всегда требует отдельного штатного решения при активном согласовании. См. [настройки согласования Session](./sessions.md).

### Ссылки на инструменты в агентах

Перечислите идентификаторы инструментов из реестра в определении агента:

```yaml
  - name: assistant
    kind: registry.entry
    meta:
      type: agent.gen1
      name: assistant
    prompt: You are a helpful assistant with tools.
    model: gpt-4o
    max_tokens: 1024
    tools:
      - app.tools:calculate
      - app.tools:search
      - app.tools:*          # wildcard: all tools in namespace
```

На инструменты также можно ссылаться с пользовательскими алиасами и контекстом:

```yaml
    tools:
      - id: app.tools:search
        alias: web_search
        context:
          api_key: "${SEARCH_API_KEY}"
```

## Выполнение инструментов

Когда шаг агента возвращает `tool_calls`, выполните их и передайте результаты обратно:

```lua
local json = require("json")
local funcs = require("funcs")

local function execute_and_continue(runner, conversation)
    while true do
        local response, err = runner:step(conversation)
        if err then return nil, err end

        local tool_calls = response.tool_calls
        if not tool_calls or #tool_calls == 0 then
            return response.result, nil
        end

        for _, tc in ipairs(tool_calls) do
            local result, call_err = funcs.call(tc.registry_id, tc.arguments)
            local result_str
            if call_err then
                result_str = json.encode({ error = tostring(call_err) })
            else
                result_str = json.encode(result)
            end

            conversation:add_function_call(tc.name, tc.arguments, tc.id)
            conversation:add_function_result(tc.name, result_str, tc.id)
        end
    end
end
```

### Поля вызова инструмента

| Поле | Тип | Описание |
|------|-----|----------|
| `id` | string | Уникальный идентификатор вызова |
| `name` | string | Имя инструмента (алиас или llm_alias) |
| `arguments` | table | Разобранные аргументы |
| `registry_id` | string | Полный идентификатор в реестре для `funcs.call()` |

<note>
Используйте <code>funcs.call(tc.registry_id, tc.arguments)</code> для выполнения инструментов. Поле <code>registry_id</code> напрямую соответствует записи инструмента в реестре.
</note>

## Потоковая передача

Передавайте ответы агента в реальном времени, используя `stream_target`:

```lua
local TOPIC = "agent_stream"

local function stream_step(runner, conversation)
    local stream_ch = process.listen(TOPIC)

    local done_ch = channel.new(1)
    coroutine.spawn(function()
        local response, err = runner:step(conversation, {
            stream_target = {
                reply_to = process.pid(),
                topic = TOPIC,
            },
        })
        done_ch:send({ response = response, err = err })
    end)

    local full_text = ""
    while true do
        local result = channel.select({
            stream_ch:case_receive(),
            done_ch:case_receive(),
        })
        if not result.ok then break end

        if result.channel == done_ch then
            process.unlisten(stream_ch)
            local r = result.value
            return full_text, r.response, r.err
        end

        local chunk = result.value
        if chunk.type == "chunk" then
            io.write(chunk.content or "")
            full_text = full_text .. (chunk.content or "")
        elseif chunk.type == "done" then
            -- wait for the step to complete
            local r, ok = done_ch:receive()
            process.unlisten(stream_ch)
            if ok and r then
                return full_text, r.response, r.err
            end
            return full_text, nil, nil
        end
    end

    process.unlisten(stream_ch)
    return full_text, nil, nil
end
```

Поток использует те же типы чанков, что и прямая потоковая передача LLM: `"chunk"`, `"thinking"`, `"tool_call"`, `"error"`, `"done"`.

<tip>
Используйте <code>coroutine.spawn</code> для запуска <code>runner:step()</code> в отдельной корутине, чтобы получать чанки потока параллельно. Используйте <code>channel.select</code> для мультиплексирования каналов потока и завершения.
</tip>

## Делегаты

Агенты могут делегировать задачи другим агентам. Делегаты отображаются как инструменты для родительского агента:

```yaml
  - name: coordinator
    kind: registry.entry
    meta:
      type: agent.gen1
      name: coordinator
    prompt: Route questions to the right specialist.
    model: gpt-4o
    max_tokens: 1024
    delegates:
      - id: app:code_agent
        name: ask_coder
        rule: for programming questions
      - id: app:math_agent
        name: ask_mathematician
        rule: for math problems
```

Вызовы делегатов появляются в `response.delegate_calls`:

```lua
local response = runner:step(conversation)

if response.delegate_calls then
    for _, dc in ipairs(response.delegate_calls) do
        -- dc.agent_id - target agent registry ID
        -- dc.name - delegate tool name
        -- dc.arguments - forwarded message
    end
end
```

Делегатов также можно добавлять во время выполнения:

```lua
ctx:add_delegates({
    { id = "app:specialist", name = "ask_specialist", rule = "for domain questions" },
})
```

## Трейты

Трейты -- это переиспользуемые возможности, которые добавляют промпты, инструменты и поведение агентам:

```yaml
  - name: assistant
    kind: registry.entry
    meta:
      type: agent.gen1
      name: assistant
    prompt: You are a helpful assistant.
    model: gpt-4o
    traits:
      - time_aware
      - id: custom_trait
        context:
          key: value
```

### Встроенные трейты

| Трейт | Описание |
|-------|----------|
| `time_aware` | Добавляет текущую дату и время в промпт |

Трейт `time_aware` принимает параметры контекста:

```yaml
    traits:
      - id: time_aware
        context:
          timezone: America/New_York
          time_interval: 15
```

### Пользовательские трейты

Трейты -- это записи реестра с `meta.type: agent.trait`. Они могут предоставлять:
- **prompt** -- статический текст, добавляемый к системному промпту
- **build_func_id** -- функция, вызываемая при компиляции для добавления инструментов, промптов, делегатов
- **prompt_func_id** -- функция, вызываемая на каждом шаге для внедрения динамического контента
- **step_func_id** -- функция, вызываемая на каждом шаге для побочных эффектов

## Память

### Статическая память

Простые элементы памяти, добавляемые к системному промпту:

```yaml
  - name: assistant
    kind: registry.entry
    meta:
      type: agent.gen1
      name: assistant
    prompt: You are a helpful assistant.
    model: gpt-4o
    memory:
      - "User prefers concise answers"
      - "Always cite sources when possible"
```

### Динамический контракт памяти

Настройка динамического извлечения памяти из внешнего источника:

```yaml
    memory_contract:
      implementation_id: app:memory_store
      context:
        user_id: "${user_id}"
      options:
        max_items: 3
        max_length: 1000
        recall_cooldown: 1
        min_conversation_length: 2
```

Контракт памяти вызывается во время `runner:step()` для извлечения релевантных элементов на основе контекста диалога. Результаты внедряются как сообщения разработчика.

| Параметр | По умолчанию | Описание |
|----------|--------------|----------|
| `max_items` | `3` | Максимальное количество элементов памяти за одно извлечение |
| `max_length` | `1000` | Максимальная общая длина в символах |
| `recall_cooldown` | `1` | Минимальное количество шагов между извлечениями |
| `min_conversation_length` | `2` | Минимальное количество ходов диалога до первого извлечения |

## Контракт резолвера

Когда `load_agent()` получает строковый идентификатор, сначала выполняется попытка разрешить его через контракт `wippy.agent:resolver`. Если резолвер не привязан или возвращает nil, используется поиск в реестре.

Это позволяет приложениям реализовать пользовательское разрешение агентов, например загрузку определений агентов из базы данных.

### Привязка резолвера

Определите функцию резолвера и привяжите её к контракту:

```yaml
entries:
  - name: agent_resolver.resolve
    kind: function.lua
    source: file://agent_resolver.lua
    method: resolve
    modules:
      - logger
    imports:
      agent_registry: wippy.agent.discovery:registry

  - name: agent_resolver_binding
    kind: contract.binding
    contracts:
      - contract: wippy.agent:resolver
        default: true
        methods:
          resolve: app:agent_resolver.resolve
```

### Реализация резолвера

Резолвер получает `{ agent_id = "..." }` и возвращает таблицу спецификации агента или nil:

```lua
local agent_registry = require("agent_registry")

local CUSTOM_PREFIX = "custom:"

function resolve(args)
    local agent_id = args.agent_id
    if not agent_id then
        return nil, "agent_id is required"
    end

    if agent_id:sub(1, #CUSTOM_PREFIX) == CUSTOM_PREFIX then
        local id = agent_id:sub(#CUSTOM_PREFIX + 1)

        -- load from database, config file, or any other source
        return {
            id = agent_id,
            name = "custom-agent",
            prompt = "You are a custom agent.",
            model = "class:balanced",
            max_tokens = 1024,
            tools = {},
        }
    end

    -- fall back to registry
    local spec, err = agent_registry.get_by_id(agent_id)
    if not spec then
        spec, err = agent_registry.get_by_name(agent_id)
    end
    return spec, err
end

return {
    resolve = resolve,
}
```

### Порядок разрешения

1. Попытка через контракт `wippy.agent:resolver` (если привязан)
2. Поиск в реестре по ID
3. Поиск в реестре по имени
4. Возврат ошибки, если не найден

Этот паттерн позволяет создавать мультитенантные приложения, где агенты настраиваются для каждого пользователя или рабочего пространства и хранятся за пределами реестра фреймворка.

## Смотрите также

- [LLM](framework/llm.md) - Базовый модуль LLM
- [Создание LLM-агента](tutorials/llm-agent.md) - Пошаговое руководство
- [Обзор фреймворка](framework/overview.md) - Использование модулей фреймворка
