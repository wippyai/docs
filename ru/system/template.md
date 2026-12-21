---
title: "Шаблонизатор"
description: "Рендеринг шаблонов с помощью CloudyKit Jet."
---

# Шаблонизатор
<secondary-label ref="external"/>

Рендеринг шаблонов с помощью [CloudyKit Jet](https://github.com/CloudyKit/jet).

## Типы записей

| Тип | Описание |
|-----|----------|
| `template.set` | Набор шаблонов с общей конфигурацией |
| `template.jet` | Отдельный шаблон |

## Наборы шаблонов

Набор — это пространство имён для связанных шаблонов. Шаблоны внутри набора разделяют конфигурацию и могут ссылаться друг на друга по имени.

```yaml
- name: views
  kind: template.set
```

Все настройки необязательны и имеют разумные значения по умолчанию:

| Поле | Тип | По умолчанию | Описание |
|------|-----|--------------|----------|
| `engine.development_mode` | bool | false | Отключить кеширование шаблонов |
| `engine.escape` | string | `html` | Экранирование подставляемых значений для HTML; `none` для обычного текста |
| `engine.delimiters.left` | string | `{{` | Открывающий разделитель |
| `engine.delimiters.right` | string | `}}` | Закрывающий разделитель |
| `engine.delimiters.comment_left` | string | `{*` | Открывающий разделитель комментария |
| `engine.delimiters.comment_right` | string | `*}` | Закрывающий разделитель комментария |
| `engine.extensions` | string[] | `[.jet, .html.jet, .jet.html]` | Суффиксы, которые пробуются при поиске шаблона по имени |
| `engine.globals` | map | - | Переменные, доступные во всех шаблонах |

## Шаблоны

Шаблоны принадлежат набору и идентифицируются по имени для внутреннего разрешения ссылок.

```yaml
- name: layout
  kind: template.jet
  set: app.views:views
  source: |
    <html>
    <body>{{ yield content() }}</body>
    </html>

- name: home
  kind: template.jet
  set: app.views:views
  source: |
    {{ extends "layout" }}
    {{ block content() }}
      <h1>Welcome, {{ name }}</h1>
    {{ end }}
```

| Поле | Тип | Обязательно | Описание |
|------|-----|-------------|----------|
| `set` | reference | Да | Родительский набор шаблонов |
| `source` | string | Да | Содержимое шаблона |

## Разрешение шаблонов

Шаблоны ссылаются друг на друга по именам, а не по ID реестра. Разрешение работает как виртуальная файловая система внутри набора:

1. По умолчанию имя записи (`entry.ID.Name`) становится именем шаблона
2. Переопределите через `meta.name` для кастомного именования:

```yaml
- name: email-welcome-v2
  kind: template.jet
  set: app.emails:templates
  meta:
    name: welcome
  source: |
    {{ include "header" }}
    Hello {{ user }}!
```

Этот шаблон регистрируется как `welcome` в наборе, так что другие шаблоны используют `{{ include "welcome" }}` или `{{ extends "welcome" }}`.

## Наследование

Шаблоны могут расширять родительские и переопределять блоки:

```yaml
# Родитель определяет точки вставки
- name: base
  kind: template.jet
  set: app.views:views
  source: |
    <html>
    <head><title>{{ yield title() }}</title></head>
    <body>{{ yield body() }}</body>
    </html>

# Потомок расширяет и заполняет блоки
- name: page
  kind: template.jet
  set: app.views:views
  source: |
    {{ extends "base" }}
    {{ block title() }}My Page{{ end }}
    {{ block body() }}<p>Content here</p>{{ end }}
```

## Lua API

См. [Модуль Template](lua/text/template.md) для операций рендеринга.

## См. также

- [Модуль Template](lua/text/template.md) — справочник Lua API
- [Файловая система](system/filesystem.md) — загрузка шаблонов с диска
- [HTTP Endpoint](http/endpoint.md) — рендеринг шаблонов из обработчиков запросов
