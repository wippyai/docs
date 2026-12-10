---
title: "Receita de Web Component"
description: "Receitas portáveis de view.component para custom elements apenas de conteúdo e para os que trazem controles."
---

# Receita de Web Component

Um web component é registrado como `view.component` e normalmente renderiza em um shadow root. Escolha a configuração válida mais enxuta.

## Variante A: apenas conteúdo

Um gráfico, diagrama, renderizador ou visualização pode omitir PrimeVue e Tailwind quando não renderiza nenhum controle e não escreve nenhum utilitário Tailwind compartilhado.

Ele ainda precisa:

- Publicar uma tag de custom element válida.
- Preservar a acessibilidade do conteúdo renderizado.
- Usar configuração e entrega de CSS suportadas pelo Wippy.
- Evitar classes privadas da facade do projeto.
- Compilar através do target Make canônico do repositório do módulo Wippy.

Se um botão, input, formulário, menu ou outro controle no estilo PrimeVue for adicionado depois, essa isenção termina.

## Variante B: com controles

Um componente com controles precisa instalar o PrimeVue através do plugin
PrimeVue do Wippy e configurar as chaves de entrega de CSS necessárias. A entrada
a seguir é o caminho Vue atualmente suportado pelo pacote:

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

Os metadados do pacote precisam identificar o mesmo custom element:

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

O build do componente usa o plugin estrito de componente do Wippy e o snapshot
completo e pinado do import map do host-alvo:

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

Use o preset Tailwind compartilhado do Wippy quando este componente escrever
utilitários Tailwind. O próprio PrimeVue não exige que um módulo invente
utilitários Tailwind.

## Regras do shadow root

- Variáveis CSS públicas podem ser herdadas dentro do shadow root.
- Regras de seletor só têm efeito se o host as entregar dentro da raiz.
- O CSS compartilhado do tema PrimeVue é uma dependência suportada.
- Classes arbitrárias da facade não são APIs portáveis.
- O posicionamento de overlay precisa ser verificado no runtime real; não force uma receita genérica de posicionamento.

## Partes de CSS e o bloco `css`

Um componente que outras pessoas podem estilizar oferece partes de CSS. O bloco opcional `css`, dentro do bloco `wippy` do `package.json`, declara essas partes, ao lado de `props` e `events`.

### Partes

- Defina o atributo padrão `part` nos principais elementos internos, por exemplo `<p part="value">`.
- Se o componente aninha outro componente, encaminhe as partes internas com `exportparts`.
- O CSS externo alcança uma parte com `my-tag::part(value)`. Todos os navegadores atuais suportam isso.
- O nome de uma parte é API pública. Renomear ou remover uma parte é uma breaking change para a versão do componente.
- Nomes de classe continuam privados. Não os use como API de estilo.

```html
<article part="card">
  <p part="value">42</p>
  <p part="delta">+3</p>
  <example-sparkline exportparts="line"></example-sparkline>
</article>
```

Uma página pode então estilizar um elemento do componente:

```css
example-kpi::part(value) {
  font-size: 2rem;
}
```

### Declare o bloco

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

- `parts` mapeia cada nome de parte para um propósito curto. Use uma string vazia quando o nome já diz tudo. Declare também uma parte que aparece só em alguns estados, porque uma única renderização não a mostra.
- `properties` mapeia cada propriedade customizada que o componente lê como gancho público de estilo para o que ela muda. Descreva aqui o conteúdo desenhado em um canvas, porque nenhuma parte o alcança.
- Os nomes seguem o padrão Custom Elements Manifest (`cssParts`, `cssProperties`), então ferramentas que o conhecem podem ler o bloco.
- O bloco descreve a API de estilo. Ele não muda nenhum comportamento em runtime.
- Um componente sem o bloco continua funcionando. Ele não declara nenhuma parte.

Limites:

| Item | Limite |
|---|---|
| Partes | No máximo 32 |
| Propriedades | No máximo 32 |
| Nome de parte | No máximo 40 caracteres, um token, sem espaço em branco |
| Nome de propriedade | Começa com `--` |
| Texto de propósito | Uma string |

Um bloco que quebra uma regra é descartado com um aviso. O componente ainda carrega.

Uma entrada do registry pode sobrescrever o bloco em `meta.css`. Veja [Web Components (view.component)](../frontend-registry/view-component.md#bloco-css). Para saber como partes e propriedades declaradas se relacionam com variáveis de tema e CSS customizado da facade, veja [Tematização: Web Components](./web-component-theming.md#estilizando-um-componente-por-fora).

## Metadados e build

Documente props e eventos tanto nos metadados do pacote quanto na entrada do registry, conforme exigido pelo schema selecionado. O bloco opcional `css` e a sobrescrita `meta.css` seguem a mesma regra. Invoque o target Make do repositório do módulo; a receita dele usa:

```text
npm run build -- --outDir <target> --emptyOutDir
```

Não invoque esse comando subjacente diretamente. No Windows, invoque
`make.bat`; ele delega ao `make.ps1`.

Veja [Autoria de Temas](./theming.md), [Contrato Tailwind](./tailwind-contract.md) e [Contrato de Build e Dependências](./build-system.md).
