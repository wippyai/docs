---
title: "Web-Component-Rezept"
description: "Portable view.component-Rezepte für rein inhaltliche und Control-tragende Custom Elements."
---

# Web-Component-Rezept

Eine Web Component wird als `view.component` registriert und rendert normalerweise in einem Shadow Root. Wählen Sie das kleinste gültige Setup.

## Variante A: nur Inhalt

Ein Chart, Diagramm, Renderer oder eine Visualisierung darf PrimeVue und Tailwind weglassen, wenn sie kein Control rendert und keine gemeinsame Tailwind-Utility schreibt.

Sie muss dennoch:

- Ein gültiges Custom-Element-Tag veröffentlichen.
- Die Barrierefreiheit der gerenderten Inhalte wahren.
- Unterstützte Wippy-Konfiguration und CSS-Auslieferung verwenden.
- Projektprivate Facade-Klassen vermeiden.
- Über das kanonische Make-Target des Wippy-Modul-Repositories bauen.

Wird später ein Button, Input, Formular, Menü oder ein anderes PrimeVue-artiges Control ergänzt, endet diese Ausnahme.

## Variante B: Control-tragend

Eine Komponente mit Controls muss PrimeVue über das Wippy-PrimeVue-Plugin
installieren und die erforderlichen CSS-Auslieferungs-Keys konfigurieren. Der
folgende Einstieg ist der aktuell vom Package unterstützte Vue-Weg:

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

Die Package-Metadaten müssen dasselbe Custom Element benennen:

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

Der Komponenten-Build verwendet das strikte Wippy-Komponenten-Plugin und den
vollständigen gepinnten Import-Map-Snapshot des Ziel-Hosts:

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

Verwenden Sie das gemeinsame Wippy-Tailwind-Preset, wenn diese Komponente
Tailwind-Utilities schreibt. PrimeVue selbst verlangt von einem Modul nicht,
Tailwind-Utilities zu erfinden.

## Shadow-Root-Regeln

- Öffentliche CSS-Variablen dürfen in den Shadow Root vererben.
- Selektor-Regeln wirken nur, wenn der Host sie in den Root liefert.
- Gemeinsames PrimeVue-Theme-CSS ist eine unterstützte Abhängigkeit.
- Beliebige Facade-Klassen sind keine portablen APIs.
- Overlay-Platzierung muss in der echten Laufzeitumgebung verifiziert werden; erzwingen Sie kein generisches Platzierungsrezept.

## CSS-Parts und der `css`-Block

Eine Komponente, die andere stylen dürfen, bietet CSS-Parts an. Der optionale `css`-Block im `wippy`-Block der `package.json` deklariert sie, neben `props` und `events`.

### Parts

- Setzen Sie das Standard-Attribut `part` auf die wichtigsten inneren Elemente, zum Beispiel `<p part="value">`.
- Wenn die Komponente eine andere Komponente verschachtelt, leiten Sie deren Parts mit `exportparts` weiter.
- CSS von außen erreicht einen Part mit `my-tag::part(value)`. Alle aktuellen Browser unterstützen das.
- Ein Part-Name ist öffentliche API. Ein Part umzubenennen oder zu entfernen ist ein Breaking Change für die Version der Komponente.
- Klassennamen bleiben privat. Verwenden Sie sie nicht als Styling-API.

```html
<article part="card">
  <p part="value">42</p>
  <p part="delta">+3</p>
  <example-sparkline exportparts="line"></example-sparkline>
</article>
```

Eine Seite kann dann ein Element der Komponente stylen:

```css
example-kpi::part(value) {
  font-size: 2rem;
}
```

### Den Block deklarieren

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

- `parts` ordnet jedem Part-Namen einen kurzen Zweck zu. Verwenden Sie einen leeren String, wenn der Name alles sagt. Deklarieren Sie auch einen Part, der nur in manchen Zuständen erscheint, weil ein einzelnes Rendering ihn nicht zeigt.
- `properties` ordnet jeder Custom Property, die die Komponente als öffentlichen Styling-Hook liest, zu, was sie ändert. Beschreiben Sie hier Inhalt, der in einem Canvas gezeichnet wird, weil kein Part ihn erreicht.
- Die Namen folgen dem Standard Custom Elements Manifest (`cssParts`, `cssProperties`), sodass Tools, die ihn kennen, den Block lesen können.
- Der Block beschreibt die Styling-API. Er ändert kein Laufzeitverhalten.
- Eine Komponente ohne den Block funktioniert weiterhin. Sie deklariert keine Parts.

Grenzen:

| Element | Grenze |
|---|---|
| Parts | Höchstens 32 |
| Properties | Höchstens 32 |
| Part-Name | Höchstens 40 Zeichen, ein Token, kein Leerraum |
| Property-Name | Beginnt mit `--` |
| Zwecktext | Ein String |

Ein Block, der eine Regel verletzt, wird mit einer Warnung verworfen. Die Komponente lädt trotzdem.

Ein Registry-Eintrag kann den Block in `meta.css` überschreiben. Siehe [Web Components (view.component)](../frontend-registry/view-component.md#css-block). Wie Parts und deklarierte Properties zu Theme-Variablen und Facade-Custom-CSS stehen, steht unter [Theming: Web Components](./web-component-theming.md#eine-komponente-von-außen-stylen).

## Metadaten und Build

Dokumentieren Sie Props und Events sowohl in den Package-Metadaten als auch im Registry-Eintrag, wie es das gewählte Schema verlangt. Der optionale `css`-Block und sein `meta.css`-Override folgen derselben Regel. Rufen Sie das Make-Target des Modul-Repositories auf; dessen Rezept verwendet:

```text
npm run build -- --outDir <target> --emptyOutDir
```

Rufen Sie dieses zugrunde liegende Kommando nicht direkt auf. Unter Windows
rufen Sie `make.bat` auf; es delegiert an `make.ps1`.

Siehe [Theme Authoring](./theming.md), [Tailwind Contract](./tailwind-contract.md) und [Build and Dependency Contract](./build-system.md).
