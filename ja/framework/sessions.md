---
title: "セッション"
description: "Release 1 のツール詳細、承認ルール、互換性。"
---

# セッション

## ツール呼び出しの詳細

Release 1 では、Session 0.8.0 と Web Host 1.0.74 でツール呼び出しの詳細を利用できます。ツール承認が有効な場合は Agent 0.5.17 を使用してください。思考の表示、`thinking_display`、閲覧者チェックは Release 2 の機能であり、Release 1 では利用できません。

要件は `wippy/session` の依存関係に設定します。Host は `GET /api/v1/sessions/capabilities` から設定を読み取ります。個別の facade 設定はありません。

| 要件 | 環境変数 | 既定値 | 値 |
|---|---|---|---|
| `session_show_tool_details` | `SESSION_SHOW_TOOL_DETAILS` | `none` | `none`, `summary`, `full` |
| `tool_approval_enforcement` | `SESSION_TOOL_APPROVAL_ENFORCEMENT` | `enforce` | `enforce`, `off` |

`session_show_tool_details` では、真偽値の `true` と文字列の `"true"` は `full` として扱います。`false` と `"false"` は `none` です。未設定の場合は警告なしで `none` を使用します。空の値や無効な値は `none` となり、解析時に警告を 1 回記録します。大文字と小文字を区別し、空白は除去しません。`tool_approval_enforcement` では、`off` 以外の値を `enforce` として扱います。

```yaml
- name: dep.wippy.session
  kind: ns.dependency
  component: wippy/session
  parameters:
    - name: session_show_tool_details
      value: full
```

アプリの設定は `arguments`、`result`、`error`、`timing` の上限です。エージェントの `wippy.session.traits:call_details`、ツールの `meta.display`、セッションの `config.call_details` は各レベルを下げられます。最も低いレベルが適用されます。読み取り時には保存時と現在の制限を両方適用し、両方のマスクを組み合わせます。上限を上げたり機密指定を外したりしても、過去の内容は公開されません。有効な表示スタンプがない行は詳細を公開しません。

| レベル | ユーザーに見える内容 |
|---|---|
| `none` | 詳細の内容はありません。公開呼び出しの状態は表示されます。 |
| `summary` | マスク済みの引数や結果から作る 1 行です。エラーは `The tool failed` を表示します。実行時間を表示できます。 |
| `full` | マスク済みの完全な値と、サイズ制限付きのプレビューです。実行時間を表示できます。 |

実行時間には承認を待つ時間を含めません。

承認待ちのネイティブカードは、`none` でもマスク済みの引数プレビューを表示します。決定後は通常の制限が適用されます。ストレージとモデルコンテキストは完全な元の値を保持します。表示制限はユーザーとクライアントに送るデータだけに適用されます。モデルは隠された値を回答に繰り返す場合があります。[ツール作者向け設定](./agents.md#tool-detail-display)を参照してください。

### REST 履歴を読むクライアント

Capabilities の `call_details: 1` を確認してください。関数行と委譲行には `details.arguments`、`details.result`、`details.error`、`details.timing` があります。各記述子の形式は次のとおりです。

```ts
type ToolDetail = {
  level: "none" | "summary" | "full"
  availability: "available" | "restricted" | "not_captured" | "pending"
  summary: string | null
  preview: { value: unknown, cut: string[], numbers: string[] } | null
  has_full: boolean
  masked_paths: string[]
}
```

`availability` は `available`、`restricted`、`not_captured`、`pending` のいずれかです。`none` では `summary` と `preview` は null、`has_full` は false、`masked_paths` は空です。取得済みの JSON null は `available` になり、値がない状態とは異なります。`preview.value` の上限は UTF-8 で 8192 バイト、コンテナの深さは 6 です。`cut` は短縮されたパス、`numbers` は正確な文字列に変換された数値のパスを示します。

管理用の履歴画面を含め、生の呼び出し `data` や `metadata.result` を読むクライアントを更新してください。表示内容の判断には `details` を使います。互換性のため両フィールドは残りますが、無制限の生データは返しません。`full` では `data` はマスク済みの引数 JSON テキスト、`metadata.result` はマスク済みのネイティブ JSON の結果または失敗値です。対応するレベル未満では null です。完全な値にはプレビューのサイズ制限を適用しません。アシスタントの回答の `data` は変わりません。

履歴レスポンスと投影された行には `details_revision` があります。`latest_message` も同じフィルターを使います。非公開呼び出しにはクライアント向けの行やイベントがありません。承認を理由に実行されなかった呼び出しでは、クライアントは承認状態から注記を作ります。保存されたモデル向け指示をエラー文として受け取りません。

### アップグレードとロールバック

Web Host 1.0.74、Session 0.8.0、Agent 0.5.17 の順にデプロイしてください。チャット外で保存された呼び出し値を表示するアプリは、許可された値を引き続き表示するために `session_show_tool_details: full` を設定します。非公開ツールと機密フィールドは隠されたままです。

ロールバックでは、先に Agent を 0.5.16 に固定し、次に Session を 0.7.4 に固定してから、利用側を再ビルドします。Session 0.7.4 は保存済みの詳細スタンプを無視します。ロールバックにより、漏えいの修正、非公開ツールのルール、`all_strict` の拒否が失われます。Release 1 の表示保証もなくなります。セキュリティが低下する操作として扱ってください。

## ツール承認の設定

ネイティブ承認が有効になるのは、`enforce` が設定され、現在のエージェントに承認トレイトがある場合だけです。`off` は承認ゲートを省略し、省略したチェックを記録します。トレイトの検証、保存済みの有効化状態、アーティファクトの分離は維持します。不明なキーを含む無効なトレイト設定は、モデル呼び出し前に `tool_approval_config_invalid` でターンを終了します。

```yaml
traits:
  - id: wippy.session.traits:tool_approval
    context:
      require: marked
      approve_all: "off"
      timeout_seconds: 900
      max_requests_per_turn: 10
```

| オプション | 既定値 | 値 |
|---|---|---|
| `require` | `marked` | `marked`, `all`, `all_strict` |
| `approve_all` | `off` | `off`, `batch`, `tool`, `session` |
| `timeout_seconds` | 900 | 30 から 3600 |
| `max_requests_per_turn` | 10 | 1 から 50 |
