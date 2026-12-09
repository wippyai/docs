---
title: "Рецепт веб-компонента"
description: "Переносимые рецепты view.component для пользовательских элементов только с содержимым и для элементов с элементами управления."
---

# Рецепт веб-компонента

Веб-компонент регистрируется как `view.component` и обычно отрисовывается в shadow root. Выбирайте наименьшую валидную конфигурацию.

## Вариант A: только содержимое

График, диаграмма, рендерер или визуализация могут обходиться без PrimeVue и Tailwind, когда они не отрисовывают ни одного элемента управления и не создают общих утилит Tailwind.

При этом всё равно необходимо:

- Публиковать валидный тег пользовательского элемента.
- Сохранять доступность отрисовываемого содержимого.
- Использовать поддерживаемую конфигурацию Wippy и доставку CSS.
- Избегать приватных для проекта классов фасада.
- Собирать через каноническую Make-цель репозитория модуля Wippy.

Если позже добавляется кнопка, поле ввода, форма, меню или другой элемент управления в духе PrimeVue, это освобождение прекращается.

## Вариант B: с элементами управления

Компонент с элементами управления должен подключать PrimeVue через плагин PrimeVue от Wippy
и настраивать требуемые ключи доставки CSS. Приведённая ниже точка входа —
текущий поддерживаемый пакетами путь для Vue:

```ts
import { defineComponent, h } from 'vue'
import Button from 'primevue/button'
import { PrimeVuePlugin } from '@wippy-fe/theme/primevue-plugin'
import {
  WippyVueElement,
  define,
  type WippyElementConfig,
} from '@wippy-fe/webcomponent-vue'
import pkg from '../package.json'

const Root = defineComponent({
  name: 'ExampleControlsRoot',
  setup() {
    return () => h(Button, { label: 'Save' })
  },
})

class ExampleControlsElement extends WippyVueElement {
  static get wippyConfig(): WippyElementConfig {
    return {
      propsSchema: pkg.wippy.props,
      hostCssKeys: ['themeConfigUrl', 'primeVueCssUrl', 'iframeCssUrl'],
    }
  }

  static get vueConfig() {
    return {
      rootComponent: Root,
      plugins: [PrimeVuePlugin],
    }
  }
}

export async function webComponent() {
  return ExampleControlsElement
}

define(import.meta.url, ExampleControlsElement)
```

Метаданные пакета должны указывать на тот же пользовательский элемент:

```json
{
  "name": "@example/controls",
  "version": "0.1.0",
  "type": "module",
  "specification": "wippy-component-1.0",
  "wippy": {
    "type": "component",
    "tagName": "example-controls",
    "props": {
      "type": "object",
      "properties": {},
      "additionalProperties": false
    }
  }
}
```

Сборка компонента использует строгий плагин компонентов Wippy и полный
закреплённый снимок import map целевого хоста:

```ts
import { defineConfig } from 'vite'
import vue from '@vitejs/plugin-vue'
import { wippyComponentPlugin } from '@wippy-fe/vite-plugin'
import hostImportMap from './wippy-import-map.json'

export default defineConfig({
  plugins: [vue(), wippyComponentPlugin({ required: true })],
  build: {
    lib: {
      entry: 'src/element.ts',
      formats: ['es'],
      fileName: 'index',
    },
    rollupOptions: {
      external: Object.keys(hostImportMap.imports),
    },
  },
})
```

Используйте общий пресет Tailwind от Wippy, когда этот компонент создаёт утилиты
Tailwind. Сам PrimeVue не требует от модуля выдумывать утилиты
Tailwind.

## Правила shadow root

- Публичные CSS-переменные могут наследоваться в shadow root.
- Правила с селекторами действуют только если хост доставляет их в этот корень.
- Общий CSS темы PrimeVue — поддерживаемая зависимость.
- Произвольные классы фасада не являются переносимыми API.
- Размещение оверлеев должно проверяться в реальной среде выполнения; не навязывайте универсальный рецепт размещения.

## Части CSS и блок `css`

Компонент, который другие могут стилизовать, предоставляет части CSS. Необязательный блок `css` в блоке `wippy` файла `package.json` объявляет их рядом с `props` и `events`.

### Части

- Задайте стандартный атрибут `part` главным внутренним элементам, например `<p part="value">`.
- Если компонент вкладывает другой компонент, передайте наружу внутренние части через `exportparts`.
- Внешний CSS обращается к части через `my-tag::part(value)`. Все современные браузеры это поддерживают.
- Имя части — публичный API. Переименование или удаление части — breaking change для версии компонента.
- Имена классов остаются приватными. Не используйте их как API оформления.

```html
<article part="card">
  <p part="value">42</p>
  <p part="delta">+3</p>
  <example-sparkline exportparts="line"></example-sparkline>
</article>
```

Тогда страница может стилизовать один элемент компонента:

```css
example-kpi::part(value) {
  font-size: 2rem;
}
```

### Объявление блока

```json
{
  "wippy": {
    "type": "component",
    "tagName": "example-kpi",
    "props": { "type": "object", "properties": {} },
    "events": { "type": "object", "properties": {} },
    "css": {
      "parts": {
        "card": "",
        "value": "",
        "delta": "The signed change. It shows only when a previous value is set.",
        "line": "The line of the sparkline. Forwarded from example-sparkline."
      },
      "properties": {
        "--example-kpi-value-size": "Font size of the value."
      }
    }
  }
}
```

- `parts` сопоставляет имя каждой части с короткой целью. Если имя говорит само за себя, используйте пустую строку. Объявляйте и часть, которая появляется только в некоторых состояниях, потому что одна отрисовка её не показывает.
- `properties` сопоставляет каждое пользовательское свойство, которое компонент читает как публичный хук оформления, с тем, что оно меняет. Здесь описывайте содержимое, нарисованное в canvas, потому что ни одна часть до него не дотянется.
- Имена следуют стандарту Custom Elements Manifest (`cssParts`, `cssProperties`), поэтому инструменты, которые его знают, могут читать блок.
- Блок описывает API оформления. Он не меняет поведение во время выполнения.
- Компонент без блока всё равно работает. Он не объявляет частей.

Ограничения:

| Элемент | Ограничение |
|---|---|
| Части | Не более 32 |
| Свойства | Не более 32 |
| Имя части | Не более 40 символов, один токен, без пробелов |
| Имя свойства | Начинается с `--` |
| Текст цели | Строка |

Блок, нарушающий правило, отбрасывается с предупреждением. Компонент всё равно загружается.

Запись реестра может переопределить блок в `meta.css`. См. [Веб-компоненты (view.component)](../frontend-registry/view-component.md#блок-css). О связи частей и объявленных свойств с переменными темы и пользовательским CSS фасада см. [Оформление: веб-компоненты](./web-component-theming.md#оформление-компонента-снаружи).

## Метаданные и сборка

Документируйте props и события и в метаданных пакета, и в записи реестра, как того требует выбранная схема. Необязательный блок `css` и его переопределение `meta.css` подчиняются тому же правилу. Вызывайте Make-цель репозитория модуля; её рецепт использует:

```text
npm run build -- --outDir <target> --emptyOutDir
```

Не вызывайте эту нижележащую команду напрямую. В Windows вызывайте
`make.bat`; он делегирует `make.ps1`.

См. [Создание темы](./theming.md), [Контракт Tailwind](./tailwind-contract.md) и [Контракт сборки и зависимостей](./build-system.md).
