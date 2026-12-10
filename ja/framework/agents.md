---
title: "エージェント"
description: "wippy/agent モジュールは、ツール使用、ストリーミング、デリゲーション、トレイト、メモリを備えた AI エージェントを構築するためのフレームワークを提供します。エージェントは宣言的に定義され、コンテキスト/ランナーパターンで実行されます。"
---

# エージェント

`wippy/agent` モジュールは、ツール使用、ストリーミング、デリゲーション、トレイト、メモリを備えた AI エージェントを構築するためのフレームワークを提供します。エージェントは宣言的に定義され、コンテキスト/ランナーパターンで実行されます。

## セットアップ

プロジェクトにモジュールを追加します:

```bash
wippy add wippy/agent
wippy install
```

エージェントモジュールには `wippy/llm` とプロセスホストが必要です。両方の依存関係を宣言します:

```yaml
version: "1.0"
namespace: app

entries:
  - name: dep.agent
    kind: ns.dependency
    component: wippy/agent
    version: "*"
```

## エージェント定義

エージェントは `meta.type: agent.gen1` を持つレジストリエントリです:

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

### エージェントフィールド

| フィールド | 型 | 説明 |
|-------|------|-------------|
| `meta.type` | string | `agent.gen1` である必要があります |
| `meta.name` | string | エージェント識別子 |
| `prompt` | string | システムプロンプト |
| `model` | string | モデル名またはクラス |
| `max_tokens` | number | 最大出力トークン数（デフォルト `512`） |
| `temperature` | number | サンプリング温度（デフォルト `0`；範囲はプロバイダ依存） |
| `thinking_effort` | number | `> 0` の場合のみモデルに転送（プロバイダ定義のスケール） |
| `thinking_display` | string | プロバイダーに要求する出力: `summarized`、`omitted`、`updates` |
| `tools` | array | ツールレジストリ ID |
| `traits` | array | トレイト参照 |
| `delegates` | array | デリゲートエージェント参照 |
| `memory` | array | 静的メモリ項目（文字列） |
| `memory_contract` | table | 動的メモリ設定 |

### プロバイダーの思考

`wippy/agent` 0.5.18 では、エージェントのレジストリエントリの `data` に `thinking_display` を設定します。検出とコンパイルはこの値を維持します。ランナーは `thinking_effort` とともに LLM 呼び出しオプションへ渡します。`agent_options.thinking_display` の文字列がレジストリ値を上書きします。未設定ならモデルルートのオプションを継承します。

`thinking_display` はプロバイダー出力の形式を要求します。`thinking_effort` を置き換えず、Session の表示権限も付与しません。返す内容はプロバイダーが制御します。[LLM のプロバイダー対応](./llm.md#provider-thinking)と [Session の表示制限と閲覧者チェック](./sessions.md)を参照してください。

閲覧者チェックのポリシーは、`session:<id>` に対する `session.details.read` を対象にします。Session は認証済みリクエストと保存行から `part`、`agent_id`、`tool_id`、`viewer_is_owner` を渡します。思考パートに `tool_id` はなく、存在しない ID は欠落フィールドです（`nexists`）。拒否や失敗はそのパートだけを `none` に下げます。許可で表示レベルを上げたり、セッションへのアクセスを付与したりはできません。[権限チェックの引数](./sessions.md#viewer-check)を参照してください。

## エージェントコンテキスト

エージェントコンテキストはメインのエントリポイントです。コンテキストを作成し、必要に応じて設定してから、エージェントをロードします:

```yaml
imports:
  agent_context: wippy.agent:context
  prompt: wippy.llm:prompt
```

```lua
local agent_context = require("agent_context")

local ctx = agent_context.new()
local runner, err = ctx:load_agent("app:assistant")
if err then
    error("Failed to load agent: " .. tostring(err))
end
```

### コンテキストメソッド

| メソッド | 説明 |
|--------|-------------|
| `agent_context.new(options?)` | 新しいコンテキストを作成 |
| `:add_tools(specs)` | 実行時にツールを追加 |
| `:add_delegates(specs)` | デリゲートエージェントを追加 |
| `:configure_delegate_tools(config)` | デリゲートをツールとして公開する方法を設定 |
| `:set_memory_contract(config)` | 動的メモリを設定 |
| `:set_context_merger(fn)` | 実行時コンテキスト更新をマージする関数を提供 |
| `:update_context(updates)` | 実行時コンテキストを更新 |
| `:load_agent(spec_or_id, options?)` | エージェントをロードしてコンパイル、ランナーを返す |
| `:switch_to_agent(id, options?)` | 別のエージェントに切り替え、`(boolean, string?)` を返す |
| `:switch_to_model(name)` | 現在のエージェントのモデルを変更、`(boolean, string?)` を返す |
| `:get_current_agent()` | 現在のランナーを取得 |
| `:get_config()` | コンテキスト設定の要約を返す |

### コンテキストオプション

```lua
local ctx = agent_context.new({
    context = { session_id = "abc", user_id = "u1" },
    delegate_tools = { enabled = true },
    enable_cache = true,
})
```

| オプション | 説明 |
|--------|-------------|
| `context` | ツールとデリゲートに転送されるベース実行時コンテキスト |
| `delegate_tools` | デフォルトのデリゲートツール設定（`configure_delegate_tools` で上書き可能） |
| `enable_cache` | プロンプトキャッシュマーカーを有効化（Claude モデル）。デフォルトは `true`。 |

### インラインスペックによるロード

レジストリエントリなしでエージェントをロードします:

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

## ステップの実行

ランナーは単一の推論ステップを実行します。会話を含むプロンプトビルダーを渡します:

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

### ステップオプション

```lua
local self_pid, pid_err = process.pid()
if pid_err then
    error("Failed to get process PID: " .. tostring(pid_err))
end

local response, err = runner:step(conversation, {
    context = { session_id = "abc" },
    stream_target = { reply_to = self_pid, topic = "stream" },
    tool_call = "auto",
})
if err then
    error("Agent step failed: " .. tostring(err))
end
```

| オプション | 型 | 説明 |
|--------|------|-------------|
| `context` | table | エージェントコンテキストにマージされる実行時コンテキスト |
| `stream_target` | table | ストリーミング: `{ reply_to, topic }` |
| `tool_call` | string | `"auto"`、`"any"`、`"none"` またはツール名 |

### ステップレスポンス

| フィールド | 型 | 説明 |
|-------|------|-------------|
| `result` | string | 生成されたテキスト |
| `tokens` | table | トークン使用量 |
| `finish_reason` | string | 停止理由 |
| `tool_calls` | table? | 実行すべきツール呼び出し |
| `delegate_calls` | table? | デリゲート呼び出し |

### ランナー統計

```lua
local stats = runner:get_stats()
-- stats.id, stats.name, stats.total_tokens
```

## ツール定義

ツールは `meta.type: tool` を持つ `function.lua` エントリです。別の `_index.yaml` で定義します:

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

### ツールメタデータ

| フィールド | 型 | 説明 |
|-------|------|-------------|
| `meta.type` | string | `tool` である必要があります |
| `meta.input_schema` | string/table | ツール引数の JSON Schema |
| `meta.llm_alias` | string | LLM に公開される名前 |
| `meta.llm_description` | string | LLM に公開される説明 |
| `meta.exclusive` | boolean | true の場合、並行するツール呼び出しをキャンセル |
| `meta.display` | table | 表示するツール詳細を制限します。 |
| `meta.private` | boolean | `true` はクライアントから呼び出しを隠します。 |
| `meta.approval` | string/table/boolean | ツールの承認方法を指定します。 |

### ツール詳細の表示 :id=tool-detail-display

Session 0.8.0 は `meta.display` でクライアントの表示を制限します。`arguments`、`result`、`error`、`timing` を `none`、`summary`、`full` に設定します。アプリ、エージェント、セッションの制限も適用されます。入力スキーマのプロパティには `writeOnly: true` を指定します。明示的な JSON Pointer マスクには `meta.display.sensitive.arguments` と `meta.display.sensitive.result` を使います。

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

Session は指定された値を `[hidden: sensitive]` に置き換え、キーを残します。マスクは要約、プレビュー、承認カード、完全な値の生成前に適用します。結果の機密パスは構造化された失敗値にも適用します。空のポインターは値全体をマスクします。チルダは `~0`、スラッシュは `~1` で表します。無効なマスクは対象部分を隠します。秘密の名前やパターンを自動検出する機能はありません。

Session は実行先へ渡す前に引数をスキーマで検証しません。各ツールは自身の入力を検証する必要があります。表示マスクはストレージやモデルコンテキストを変更しません。[Session の詳細レベルと REST フィールド](./sessions.md)を参照してください。

### Release 1 の承認ルール

`wippy.session.traits:tool_approval` に `require: marked`、`all`、`all_strict` を設定します。承認が有効な場合、`marked` は指定された公開ツールの承認を求めます。`all` と `all_strict` は公開呼び出しと委譲の承認を求めます。未指定の非公開ツールは `marked` と `all` で表示せずに実行されます。`all_strict` は実行を禁止します。

未指定のツールでは `meta.approval` は省略するか `false` にします。`required` と `true` はネイティブ承認を要求します。`tool_asks_user` は自身の UI を使います。不正な承認値は `required` として扱い、警告を記録します。オブジェクト形式の `approval: { required: true, approve_all: true }` は、エージェントが `approve_all: "off"` を設定していても、そのツールの承認を提示できます。

`approval: required` の非公開ツールはネイティブカードを表示できません。Session は実行先へ渡す前にツールを隠します。ブロックされた呼び出しは実行されません。繰り返すと、一般的なメッセージでターンが終了します。承認要件を外すか、ツールを公開して詳細表示を制限してください。設定診断はノード起動時にも行い、共通の頻度制限を使います。

自身の UI で同意を求める公開または非公開ツールには `approval: tool_asks_user` を使います。すべての要件モードで使用でき、ネイティブカードや Approve all の許可は使いません。ツール作者が同意処理を実装する必要があります。一般のツールには、ターン自身の接続にマウントされた承認画面が必要です。Attention ツールには宣言された UI グループが必要です。Session は実行開始時にも利用可能性を確認します。

Agent 0.5.17 は非公開の Attention ツール `ui_action_confirm`、`ui_action_select`、`ui_action_capture_visual` に `approval: tool_asks_user` を指定します。承認が有効な場合は Session 0.8.0 が必要です。Session 0.7.x はカードを表示します。Attention の読み取り、コンテキスト制御、ハイライトは非公開かつ未指定のため、`all_strict` では除外されます。利用不可として終了した Attention の読み取りや UI 操作は、ツールエラー `UI action unavailable: <reason>` を返します。

ツールの `_control` オーバーレイやエージェント切り替えで承認トレイトを外すと、戻るまでネイティブ承認が無効になります。保存された要件は `marked < all < all_strict` の厳しい順序を保持し、トレイトが戻ると再適用されます。Approve all は対象の公開呼び出しのみを含みます。`approval: { required: true, approve_all: false }` は、承認が有効な間は毎回個別のネイティブ決定が必要です。[Session の承認設定](./sessions.md)を参照してください。

### エージェントでのツール参照

エージェント定義にツールレジストリ ID をリストします:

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

カスタムエイリアスとコンテキストを指定してツールを参照することもできます:

```yaml
    tools:
      - id: app.tools:search
        alias: web_search
        context:
          api_key: "${SEARCH_API_KEY}"
```

## ツール実行

エージェントステップが `tool_calls` を返した場合、それを実行して結果をフィードバックします:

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

            conversation:add_function_call(tc.name, json.encode(tc.arguments), tc.id)
            conversation:add_function_result(tc.name, result_str, tc.id)
        end
    end
end
```

### ツール呼び出しフィールド

| フィールド | 型 | 説明 |
|-------|------|-------------|
| `id` | string | 一意の呼び出し識別子 |
| `name` | string | ツール名（エイリアスまたは llm_alias） |
| `arguments` | table | パース済み引数 |
| `registry_id` | string | `funcs.call()` 用の完全なレジストリ ID |

<note>
ツールの実行には <code>funcs.call(tc.registry_id, tc.arguments)</code> を使用します。<code>registry_id</code> フィールドは、レジストリ内のツールのエントリに直接対応します。
</note>

エージェントのツールアクセスと可観測性がどのように保護されるかについては、[セキュリティモデル](concepts/security-model.md)を参照してください。

## ストリーミング

`stream_target` を使用してエージェントのレスポンスをリアルタイムでストリーミングします:

```lua
local TOPIC = "agent_stream"

local function stream_step(runner, conversation)
    local stream_ch, listen_err = process.listen(TOPIC)
    if listen_err then
        return nil, nil, listen_err
    end

    local function finish(text, response, err)
        local ok, cleanup_err = process.unlisten(stream_ch)
        if not ok then
            cleanup_err = cleanup_err or "Failed to remove agent stream listener"
            if err then
                return text, nil, tostring(err) .. "; cleanup failed: " .. tostring(cleanup_err)
            end
            return text, nil, cleanup_err
        end
        if err then
            return text, nil, err
        end
        return text, response, nil
    end

    local self_pid, pid_err = process.pid()
    if pid_err then
        return finish("", nil, pid_err)
    end

    local done_ch = channel.new(1)
    coroutine.spawn(function()
        local response, err = runner:step(conversation, {
            stream_target = {
                reply_to = self_pid,
                topic = TOPIC,
            },
        })
        done_ch:send({ response = response, err = err })
    end)

    local full_text = ""
    local step_result = nil
    local stream_done = false
    local stream_err = nil

    while true do
        local cases = {}
        if not stream_done then
            table.insert(cases, stream_ch:case_receive())
        end
        if not step_result then
            table.insert(cases, done_ch:case_receive())
        end

        local result = channel.select(cases)
        if not result.ok then
            return finish(full_text, nil, "Agent stream closed before completion")
        end

        if result.channel == done_ch then
            step_result = result.value
            if step_result.err then
                return finish(full_text, nil, step_result.err)
            end
            if stream_done then
                return finish(full_text, step_result.response, stream_err)
            end
        else
            local chunk = result.value
            if chunk.type == "chunk" then
                local content = chunk.content or ""
                print(content)
                full_text = full_text .. content
            elseif chunk.type == "error" then
                stream_done = true
                stream_err = chunk.error and chunk.error.message or "Agent stream failed"
            elseif chunk.type == "done" then
                stream_done = true
            end

            if stream_done and step_result then
                return finish(full_text, step_result.response, stream_err)
            end
        end
    end
end
```

ストリームは直接 LLM ストリーミングと同じチャンクタイプを使用します: `"chunk"`、`"thinking"`、`"tool_call"`、`"error"`、`"done"`。

<tip>
<code>coroutine.spawn</code> を使用して <code>runner:step()</code> を別のコルーチンで実行し、ストリームチャンクを並行して受信できるようにします。<code>channel.select</code> を使用してストリームチャネルと完了チャネルを多重化します。
</tip>

## デリゲート

エージェントは他のエージェントにデリゲートできます。デリゲートは親エージェントにとってツールとして表示されます:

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

デリゲート呼び出しは `response.delegate_calls` に含まれます:

```lua
local response, err = runner:step(conversation)
if err then
    error("Delegate step failed: " .. tostring(err))
end

if response.delegate_calls then
    for _, dc in ipairs(response.delegate_calls) do
        -- dc.agent_id - target agent registry ID
        -- dc.name - delegate tool name
        -- dc.arguments - forwarded message
    end
end
```

実行時にデリゲートを追加することもできます:

```lua
ctx:add_delegates({
    { id = "app:specialist", name = "ask_specialist", rule = "for domain questions" },
})
```

## トレイト

トレイトは、プロンプト、ツール、動作をエージェントに提供する再利用可能なケイパビリティです:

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

### 組み込みトレイト

| トレイト | 説明 |
|-------|-------------|
| `time_aware` | 現在の日付と時刻をプロンプトに注入 |

`time_aware` トレイトはコンテキストオプションを受け付けます:

```yaml
    traits:
      - id: time_aware
        context:
          timezone: America/New_York
          time_interval: 15
```

### カスタムトレイト

トレイトは `meta.type: agent.trait` を持つレジストリエントリです。以下を提供できます:
- **prompt** - システムプロンプトに追加される静的テキスト
- **build_func_id** - コンパイル時に呼び出され、ツール、プロンプト、デリゲートを提供する関数
- **prompt_func_id** - 各ステップで呼び出され、動的コンテンツを注入する関数
- **step_func_id** - 各ステップで副作用のために呼び出される関数

## メモリ

### 静的メモリ

システムプロンプトに追加されるシンプルなメモリ項目:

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

### 動的メモリコントラクト

外部ソースからの動的メモリ呼び出しを設定します:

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

メモリコントラクトは `runner:step()` の実行中に呼び出され、会話コンテキストに基づいて関連する項目を呼び出します。結果は開発者メッセージとして注入されます。

| オプション | デフォルト | 説明 |
|--------|-----------|-------------|
| `max_items` | `3` | 1回の呼び出しあたりの最大メモリ項目数 |
| `max_length` | `1000` | 最大合計文字数 |
| `recall_cooldown` | `1` | 呼び出し間の最小ステップ数 |
| `min_conversation_length` | `2` | 最初の呼び出しまでの最小会話ターン数 |

## リゾルバーコントラクト

`load_agent()` が文字列識別子を受け取ると、まず `wippy.agent:resolver` コントラクトによる解決を試みます。リゾルバーがバインドされていないか、リゾルバーが nil を返した場合、レジストリルックアップにフォールバックします。

これにより、アプリケーションはデータベースからエージェント定義をロードするなど、カスタムのエージェント解決を実装できます。

### リゾルバーのバインド

リゾルバー関数を定義し、コントラクトにバインドします:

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

### リゾルバーの実装

リゾルバーは `{ agent_id = "..." }` を受け取り、エージェントスペックテーブルまたは nil を返します:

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

### 解決順序

1. `wippy.agent:resolver` コントラクトを試行（バインドされている場合）
2. ID によるレジストリルックアップを試行
3. 名前によるレジストリルックアップを試行
4. 見つからない場合はエラーを返す

このパターンにより、エージェントがユーザーごとまたはワークスペースごとに設定され、フレームワークのレジストリ外に保存されるマルチテナントアプリケーションが可能になります。

## 関連項目

- [LLM](framework/llm.md) - 基盤となる LLM モジュール
- [LLM エージェントの構築](tutorials/llm-agent.md) - ステップバイステップのチュートリアル
- [フレームワーク概要](framework/overview.md) - フレームワークモジュールの使用方法
