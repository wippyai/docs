---
title: "Web コンポーネントのレシピ"
description: "コンテンツのみのカスタム要素と、コントロールを含むカスタム要素のための可搬な view.component レシピ。"
---

# Web コンポーネントのレシピ

Web コンポーネントは `view.component` として登録され、通常は shadow root 内でレンダリングされます。妥当な範囲で最小の構成を選んでください。

## バリアント A: コンテンツのみ

チャート、ダイアグラム、レンダラー、ビジュアライゼーションは、コントロールを一切レンダリングせず、共有 Tailwind ユーティリティを記述しない場合、PrimeVue と Tailwind を省略できます。

それでも次は必須です。

- 妥当なカスタム要素タグを公開すること。
- レンダリングされるコンテンツのアクセシビリティを保つこと。
- サポートされる Wippy の設定と CSS 配信を使うこと。
- プロジェクト私有のファサードクラスを避けること。
- Wippy モジュールリポジトリの正典の Make ターゲットでビルドすること。

後からボタン、入力、フォーム、メニュー、その他 PrimeVue 相当のコントロールを追加した時点で、この免除は終了します。

## バリアント B: コントロールを含む

コントロールを持つコンポーネントは、Wippy の PrimeVue プラグインを通じて PrimeVue をインストールし、必要な CSS 配信キーを設定しなければなりません。次のエントリは、現在パッケージがサポートする Vue の書き方です。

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

パッケージのメタデータは、同じカスタム要素を示していなければなりません。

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

コンポーネントのビルドでは、厳格な Wippy コンポーネントプラグインと、ピン留めされた対象ホストの完全なインポートマップスナップショットを使用します。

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

このコンポーネントが Tailwind ユーティリティを記述する場合は、共有の Wippy Tailwind プリセットを使用してください。PrimeVue 自体は、モジュールが Tailwind ユーティリティを発明することを要求しません。

## shadow root のルール

- 公開された CSS 変数は shadow root へ継承されます。
- セレクターのルールは、ホストがそれらをルートへ配信した場合にのみ効きます。
- 共有の PrimeVue テーマ CSS はサポートされる依存関係です。
- 任意のファサードクラスは可搬な API ではありません。
- オーバーレイの配置は実際のランタイムで検証しなければなりません。汎用的な配置レシピを押し付けないでください。

## CSS パーツと `css` ブロック

他者がスタイルを当てる可能性のあるコンポーネントは、CSS パーツを提供します。`package.json` の `wippy` ブロックにある任意の `css` ブロックが、`props` や `events` と並んでパーツを宣言します。

### パーツ

- 主要な内側の要素に、標準の `part` 属性を設定します。例: `<p part="value">`。
- コンポーネントが別のコンポーネントを入れ子にする場合は、内側のパーツを `exportparts` で転送します。
- 外側の CSS は `my-tag::part(value)` でパーツに到達します。現在のすべてのブラウザーがこれをサポートします。
- パーツ名は公開 API です。パーツの名前変更や削除は、そのコンポーネントのバージョンにとって破壊的変更です。
- クラス名は私有のままです。スタイルの API として使わないでください。

```html
<article part="card">
  <p part="value">42</p>
  <p part="delta">+3</p>
  <example-sparkline exportparts="line"></example-sparkline>
</article>
```

これで、ページはコンポーネントの1つの要素にスタイルを当てられます。

```css
example-kpi::part(value) {
  font-size: 2rem;
}
```

### ブロックを宣言する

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

- `parts` は、各パーツ名を短い目的の説明に対応づけます。名前だけで十分に分かる場合は空文字列を使います。一部の状態でのみ現れるパーツも宣言してください。1回のレンダリングでは、そのパーツが見えないためです。
- `properties` は、コンポーネントが公開のスタイルフックとして読み取る各カスタムプロパティを、それが何を変えるかに対応づけます。canvas に描画されるコンテンツはここに記述してください。どのパーツもそこには到達できないためです。
- 名前は Custom Elements Manifest 標準（`cssParts`、`cssProperties`）に従うため、この標準を知るツールがこのブロックを読み取れます。
- このブロックはスタイルの API を記述します。ランタイムの動作は変えません。
- このブロックがないコンポーネントも動作します。その場合、パーツは宣言されません。

制限:

| 項目 | 制限 |
|---|---|
| パーツ | 最大 32 個 |
| プロパティ | 最大 32 個 |
| パーツ名 | 最大 40 文字、1つのトークン、空白なし |
| プロパティ名 | `--` で始まる |
| 目的の説明 | 文字列 |

ルールに違反したブロックは、警告とともに破棄されます。コンポーネントはそのままロードされます。

レジストリエントリは、`meta.css` でこのブロックをオーバーライドできます。[Web コンポーネント (view.component)](../frontend-registry/view-component.md#css-ブロック) を参照してください。パーツと宣言済みプロパティが、テーマ変数やファサードのカスタム CSS とどう関係するかは、[テーマ: Webコンポーネント](./web-component-theming.md#コンポーネントを外側からスタイルする) を参照してください。

## メタデータとビルド

選択したスキーマが要求するとおり、props と events をパッケージのメタデータとレジストリエントリの両方に記載してください。任意の `css` ブロックとその `meta.css` オーバーライドにも、同じルールが適用されます。モジュールリポジトリの Make ターゲットを呼び出します。そのレシピは次を使用します。

```text
npm run build -- --outDir <target> --emptyOutDir
```

この裏側のコマンドを直接実行しないでください。Windows では `make.bat` を呼び出します。`make.bat` は `make.ps1` へ委譲します。

[テーマの記述](./theming.md)、[Tailwind 契約](./tailwind-contract.md)、[ビルドと依存関係の契約](./build-system.md) を参照してください。
