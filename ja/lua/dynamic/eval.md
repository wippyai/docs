---
title: "動的評価"
description: "サンドボックス環境と制御されたモジュールアクセスにより、コードを実行時に動的に実行します。"
---

# 動的評価

サンドボックス環境と制御されたモジュールアクセスにより、コードを実行時に動的に実行します。

## 2つのシステム

Wippyは2つの評価システムを提供しています:

| システム | 目的 | ユースケース |
|--------|---------|----------|
| `expr` | 式評価 | 設定、テンプレート、シンプルな計算 |
| `eval_runner` | 完全なLua実行 | プラグイン、ユーザースクリプト、動的コード |

## exprモジュール

expr-lang構文を使用した軽量な式評価。

```lua
local expr = require("expr")

local result, err = expr.eval("x + y * 2", {x = 10, y = 5})
-- result = 20
```

### 式のコンパイル

一度コンパイルして何度も実行:

```lua
local program, err = expr.compile("price * quantity")

local total1 = program:run({price = 10, quantity = 5})
local total2 = program:run({price = 20, quantity = 3})
```

### サポートされる構文

```lua
-- 算術
expr.eval("1 + 2 * 3")           -- 7
expr.eval("10 / 2 - 1")          -- 4
expr.eval("10 % 3")              -- 1

-- 比較
expr.eval("x > 5", {x = 10})     -- true
expr.eval("x == y", {x = 1, y = 1}) -- true

-- ブール
expr.eval("a && b", {a = true, b = false})  -- false
expr.eval("a || b", {a = true, b = false})  -- true
expr.eval("!a", {a = false})     -- true

-- 三項演算子
expr.eval("x > 0 ? 'positive' : 'negative'", {x = 5})

-- 関数
expr.eval("max(1, 5, 3)")        -- 5
expr.eval("min(1, 5, 3)")        -- 1
expr.eval("len([1, 2, 3])")      -- 3

-- 配列
expr.eval("[1, 2, 3][0]")        -- 1

-- 文字列連結
expr.eval("'hello' + ' ' + 'world'")
```

## eval_runnerモジュール

セキュリティ制御付きの完全なLua実行。

```lua
local runner = require("eval_runner")

local result, err = runner.run({
    source = [[
        local function double(x)
            return x * 2
        end
        return { double = double }
    ]],
    method = "double",
    args = {21}
})
-- result = 42
```

### 設定

| パラメータ | 型 | 説明 |
|-----------|------|-------------|
| `source` | string | Luaソースコード（必須） |
| `method` | string | 返されたテーブル内で呼び出す関数 |
| `args` | any[] | 関数に渡す引数 |
| `modules` | string[] | 許可される組み込みモジュール |
| `imports` | table | インポートするレジストリエントリ |
| `context` | table | `ctx`として利用可能な値 |
| `allow_classes` | string[] | 追加のモジュールクラス |
| `custom_modules` | table | モジュールとしてのカスタムテーブル |
| `limits` | table | この実行に対する実行制限 |

### ステップ制限

`limits.max_steps`は1回の`runner.run`が実行できる長さを制限します:

```lua
local result, err = runner.run({
    source = user_source,
    method = "main",
    limits = {max_steps = 500}
})
```

1ステップはevalスケジューラの1ターンです。プログラムはyieldするか終了するまで進み、resumeごとに1ステップを消費します。yield間の純粋な計算はどれだけ長く実行されても1ステップとして数えられるため、この制限はCPU時間ではなくスケジューリングのターン数を制限します。

カウントが制限を超えると実行は停止し、`eval exceeded maximum step limit`とともに`errors.INTERNAL`を返します。

`max_steps = 0`は無制限を意味します。`limits`を省略するとホストのデフォルトを継承します:

```yaml
# .wippy.yaml
lua:
  eval:
    max_steps: 10000  # limits.max_steps を持たない実行のデフォルト予算
                      # 0 = 無制限。負の値は起動に失敗します
```

`limits`は`runner.run`にのみ適用されます。`runner.compile`は制限を受け付けません。`limits`は`max_steps`のみを含むテーブルでなければならず、`max_steps`は非負の整数でなければなりません。それ以外はプログラムの実行前に`errors.INVALID`を返します。

### モジュールアクセス

許可されるモジュールをホワイトリスト化:

```lua
runner.run({
    source = [[
        local json = require("json")
        return json.encode({hello = "world"})
    ]],
    modules = {"json"}
})
```

リストにないモジュールはrequireできません。

### レジストリインポート

レジストリからエントリをインポート:

```lua
runner.run({
    source = [[
        local data = ...
        local utils = require("utils")
        return utils.format(data)
    ]],
    imports = {
        utils = "app.lib:utilities"
    },
    args = {{key = "value"}}
})
```

### 特権インポート

インポートには、eval対象のコード自体からは見えないモジュールを付与できます。`id`と`modules`を持つテーブル形式を使用します：

```lua
runner.run({
    source = [[
        local pricing = require("pricing")
        return pricing.quote(...)
    ]],
    modules = {"json"},
    imports = {
        pricing = { id = "app.lib:pricing", modules = {"funcs"} }
    },
})
```

`pricing`ライブラリは`funcs`が利用可能な独自のスコープ付き環境で実行されます。eval対象のソースは`funcs`を直接requireしたり到達したりできません。インポートにモジュールを付与するには、呼び出し元がそのモジュールに対する`eval.module`権限を保持している必要があります — 呼び出し元自身に許可されている範囲を超えてケイパビリティを委譲することはできません。

### カスタムモジュール

カスタムテーブルを注入します:

```lua
runner.run({
    source = [[
        return sdk.version
    ]],
    custom_modules = {
        sdk = {version = "1.0.0", api_key = "xxx"}
    }
})
```

### コンテキスト値

`ctx`としてアクセス可能なデータを渡す:

```lua
runner.run({
    source = [[
        return "Hello, " .. ctx.get("user")
    ]],
    context = {user = "Alice"}
})
```

### プログラムのコンパイル

`runner.compile` はソースを検証し、実行せずにそのエントリポイントとモジュールを報告します:

```lua
local program, err = runner.compile([[
    local function process(x)
        return x * 2
    end
    return { process = process }
]], "process", {modules = {"json"}})

program:method()   -- "process"  (string)
program:modules()  -- {"json"}    (string[])
```

オプションテーブルは `runner.run` と同じ `modules` と `imports` フィールドを受け付け、同じ `eval.module` と `eval.import` の権限チェックが適用されます。コンパイル済みプログラムは情報提供用です。実行するには、ソースとメソッドを指定して `runner.run` を呼び出します。

## セキュリティモデル

### モジュールクラス

モジュールは機能によって分類:

| クラス | 説明 | デフォルト |
|-------|-------------|---------|
| `deterministic` | 純粋関数 | 許可 |
| `encoding` | データエンコーディング | 許可 |
| `time` | 時間操作 | 許可 |
| `nondeterministic` | ランダムなど | 許可 |
| `process` | spawn、レジストリ | ブロック |
| `storage` | ファイル、データベース | ブロック |
| `network` | HTTP、ソケット | ブロック |

### ブロックされたクラスの有効化

```lua
runner.run({
    source = [[
        local http = require("http_client")
        return http.get("https://api.example.com")
    ]],
    modules = {"http_client"},
    allow_classes = {"network"}
})
```

### 権限チェック

システムは以下の権限をチェック:

- `eval.compile` - コンパイル前
- `eval.run` - 実行前
- `eval.module` - ホワイトリスト内の各モジュール、および特権インポートに付与された各モジュール
- `eval.import` - 各レジストリインポート
- `eval.class` - 各許可されたクラス

これらはセキュリティポリシーで設定します。

## コンパイルキャッシュ

コンパイル済みプログラムは、ソース、メソッド、モジュール、許可クラスをキーとするLRUにキャッシュされます — 同一コードの繰り返し実行では再コンパイルがスキップされます。インポートとコンテキストは実行時にバインドされ、キャッシュキーには影響しません。

```yaml
# .wippy.yaml
lua:
  eval:
    cache_size: 256   # エントリ数。0以下でキャッシュ無効（デフォルト: 256）
    cache_ttl: 0      # 有効期限。0 = 無期限（デフォルト: 0）
```

## エラー処理

```lua
local result, err = runner.run({...})
if err then
    if err:kind() == errors.PERMISSION_DENIED then
        -- セキュリティポリシーによりアクセス拒否
    elseif err:kind() == errors.INVALID then
        -- 無効なソースまたは設定
    elseif err:kind() == errors.INTERNAL then
        -- 実行またはコンパイルエラー
    end
end
```

## ユースケース

### プラグインシステム

```lua
local plugins, err = registry.find({["meta.type"] = "plugin"})
if err then return nil, err end

for _, plugin in ipairs(plugins) do
    local _, run_err = runner.run({
        source = plugin.data.source,
        method = "init",
        modules = {"json", "time"},
        context = {config = app_config}
    })
    if run_err then return nil, run_err end
end
```

### テンプレート評価

```lua
local template = "Hello, {{name}}! You have {{count}} messages."
local compiled = expr.compile("name")

-- 高速な繰り返し評価
for _, user in ipairs(users) do
    local greeting = compiled:run({name = user.name})
end
```

### ユーザースクリプト

```lua
local user_code = request:body()

local result, err = runner.run({
    source = user_code,
    modules = {"json", "text"},  -- 安全なモジュールのみ
    context = {data = input_data}
})
```

## 関連項目

- [式言語](lua/dynamic/expression.md) - 式言語リファレンス
- [コマンド実行](lua/dynamic/exec.md) - システムコマンド実行
- [セキュリティ](lua/security/security.md) - セキュリティポリシー
