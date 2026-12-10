---
title: "セッション"
description: "Release 1 と Release 2 のツール詳細、思考表示、閲覧者チェック、互換性。"
---

# セッション

## ツール呼び出しの詳細

Release 1 では、Session 0.8.0 と Web Host 1.0.74 でツール呼び出しの詳細を利用できます。ツール承認が有効な場合は Agent 0.5.17 を使用してください。Release 2 は Session 0.9.0、Web Host 1.0.75（新しい `@wippy-fe/thinking` を含む npm パッケージ 0.0.75）、`wippy/llm` 0.5.31、`wippy/agent` 0.5.18 でプロバイダーの思考表示と閲覧者チェックを追加します。

要件は `wippy/session` の依存関係に設定します。Host は `GET /api/v1/sessions/capabilities` から設定を読み取ります。個別の facade 設定はありません。

| 要件 | 環境変数 | 既定値 | 値 |
|---|---|---|---|
| `session_show_tool_details` | なし | `none` | `none`, `summary`, `full` |
| `session_show_thinking` | なし | `none` | `none`, `summary`, `full` |
| `session_thinking_stream` | なし | `live` | `live`, `after_step` |
| `details_viewer_check` | なし | `false` | `true`, `false` |
| `tool_approval_enforcement` | `SESSION_TOOL_APPROVAL_ENFORCEMENT` | `enforce` | `enforce`, `off` |

`session_show_tool_details` では、真偽値の `true` と文字列の `"true"` は `full` として扱います。`false` と `"false"` は `none` です。未設定の場合は警告なしで `none` を使用します。空の値や無効な値は `none` となり、解析時に警告を 1 回記録します。大文字と小文字を区別し、空白は除去しません。`tool_approval_enforcement` では、`off` 以外の値を `enforce` として扱います。

表示レベル、思考ストリーム、閲覧者チェックの設定はレジストリパラメーターです。環境変数はありません。Session 依存関係の `parameters:`、または `-o wippy.session:<name>:default=<value>` で設定します。

`session_show_thinking` の解析ルールは `session_show_tool_details` と同じです。`none` では思考内容を送りません。`summary` ではラベルと時間を送ります。`full` ではプロバイダーの読めるテキストを送れます。エージェントとセッションの制限でレベルを下げられます。

`session_thinking_stream` が未設定なら `live` を使います。空の値、真偽値などの無効な値では `after_step` を使い、解析時に WARN を 1 回記録します。`after_step` はステップ中にマーカーだけを送り、マスク済みテキストを履歴から返します。

`details_viewer_check` が未設定なら `false` を使います。真偽値 `true` または文字列 `"true"` で有効になります。`false` または `"false"` で無効になります。空文字列を含むその他の設定値はチェックを有効にし、解析時に WARN を 1 回記録します。YAML の null は未設定です。CLI の文字列 `"null"` は無効な値です。設定文字列はすべて大文字と小文字を区別し、空白を除去しません。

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

### プロバイダーの思考

クライアントはモデルステップごとに思考ボックスを 1 つ表示し、ツール行と順番に並べます。思考チャンクには `type: "thinking"`、`session_id`、`response_id`、`details_revision` があります。`response_id` はモデルステップの ID です。ユーザーメッセージやツール呼び出しの ID ではありません。履歴行の最上位の `response_id` でライブボックスと対応付けます。

Session は `state: "started"` と `state: "finished"` のマーカーを生成します。テキスト差分は `content` を使い、`kind` を含むことがあります。終了には `duration_ms` と `outcome`（`completed`、`stopped`、`error`）があります。マーカーにテキストはありません。複数のプロバイダーブロックも 1 組のマーカーを使います。思考の証拠がないステップにマーカーはありません。アプリ設定の `none` はすべての思考チャンクを抑止します。

REST のアシスタント行はツール記述子と同じフィールドを持つ `details.thinking` を返します。`full` かつ `available` の場合だけ、完全なマスク済みテキストを `details.thinking.text` に追加します。`summary` はラベルと時間だけを返します。`none` は内容を返しません。プロバイダーによる省略が判明している場合は `provider_withheld`、未取得なら `not_captured` です。思考では `masked_paths: []` となり、履歴の `pending` 状態はありません。アシスタントの `data` は回答のままです。REST は内部の `metadata.thinking` やプロバイダーの再生ブロックを返しません。

`metadata.reasoning` にあるのは `duration_ms` と `kind` だけです。種類は `summary`、`text`、`progress`、`withheld`、`none` です。未計測の時間は null です。時間は観測した思考区間を表し、プロバイダーの CPU 時間や課金時間ではありません。内容を含まない reasoning はどのレベルでも残る場合があります。

機能情報は `call_details: 1` を維持し、`session_show_thinking`、設定された `session_thinking_stream`、`thinking_stream`、`details_viewer_check` を追加します。`thinking_stream` が true になるのは、アプリの思考設定が `full`、モードが `live`、閲覧者チェックが無効の場合だけです。ライブテキストにはステップの実効レベル `full` も必要です。思考機能情報がなければ無効です。セッション取得の `session.details.thinking` は上限で、行記述子はそれより低い場合があります。履歴、行、セッション取得、チャンクは `details_revision` を持ちます。新しいリビジョンは読み込み済みまたは送信待ちの詳細内容を無効にします。

`after_step` では Session が思考チャンクを結合してからマスクします。セッション内のツール引数や結果にある機密文字列と完全一致する部分を `[hidden: sensitive]` に置き換えます。以前のターンや非公開ツールの値も対象です。保存時と現在のマークを使い、入力スキーマの `writeOnly` も含みます。マークされたオブジェクトや配列では、配下の文字列を使います。Unicode コードポイントが 4 つ以上の文字列だけが対象です。照合は大文字と小文字を区別し、正規化しません。重なる一致や隣接する一致は 1 つの非表示範囲にまとめます。10 000 件を超える一致があればテキスト全体を隠します。

REST は両ストリームモードで取得した全文をマスクします。`live` のライブテキストはマスクしません。転送チャンク間で分かれた値は結合後にマスクします。モデルが書き換えた値、生成テキスト内で分割した値、言い換えた値はマスクしません。秘密情報の自動検出はありません。

思考だけで、回答、ツール呼び出し、ビヘイビアラウンド、最終的なアーティファクト表示のないステップは、アシスタント行、表示スタンプ、reasoning 記録を作りません。ライブテキストが表示されていても、再読み込み後には復元できません。`after_step` はそのステップのマーカーだけを送り、最終テキストを返しません。

### 閲覧者チェック :id=viewer-check

`details_viewer_check` が有効なら、Session は認証済み閲覧者のアクターとスコープを使い、投影する各 REST 行の各パートをチェックします。

```lua
security.can("session.details.read", "session:<id>", {
    part = part,
    agent_id = agent_id,
    tool_id = tool_id,
    viewer_is_owner = viewer_is_owner,
})
```

`part` は呼び出し行では `arguments`、`result`、`error`、`timing`、アシスタント行では `thinking` です。`agent_id` は行のエージェントです。`tool_id` はツールのレジストリ ID で、思考にはありません。存在しない ID は省略し、ポリシーは欠落フィールドとして扱います（`nexists`）。`viewer_is_owner` は閲覧者のアクター ID とセッションのユーザー ID を比較します。

拒否、返されたエラー、発生したエラー、アクターの欠落は、そのパートを `none` に下げます。許可が保存済みまたは現在の制限を上げることはありません。判断のキャッシュは、同じリクエストとセッション内の同じ引数だけに使います。チェックはセッションへのアクセスを付与せず、所有者のアクセス範囲も広げません。投影された `latest_message` や詳細を返す他の REST パスにも適用します。

ライブイベントは `full` かつ `available` でも記述子だけを持ちます。`summary` と `preview` は null、`has_full` は false、`masked_paths` は空です。思考テキストとエラーテキストは省略し、時間は null です。承認待ちのマスク済みプレビューは同意用の例外を維持します。思考は実効的に `after_step` を使い、内容のないマーカーと null の終了時間を送ります。機能情報は `thinking_stream: false` を返し、設定されたモードは維持します。ツール行や思考ボックスを開くと、チェック済み REST 履歴を読みます。

各履歴取得は、ロガー `session.details.audit`、メッセージ `history read` の構造化 INFO 記録を 1 つ書きます。フィールドは `reader_id`、`session_id`、`details_revision`、`rows`、`at`（UTC RFC 3339）だけです。`rows` は非公開行の除外後に返す行数で、0 も含みます。内容やパート名は記録せず、どのボックスを開いたかも示しません。Session 0.9.0 では、ログの失敗で取得は失敗しません。Session 0.9.1 以降では、記録を書けない場合、取得は HTTP 500 で失敗し、履歴を返しません。チェックが無効なら記録はありません。投影した最新行だけの取得は履歴取得の監査ではありません。

### アップグレードとロールバック

Release 2 には Session 0.9.0、Web Host 1.0.75（npm パッケージ 0.0.75）、`wippy/llm` 0.5.31、`wippy/agent` 0.5.18 を使います。`details_viewer_check` を有効にする前に、チェック済み詳細を読み込める Host をデプロイします。Web Host 1.0.74 以前では、チェックが有効なとき、許可されたライブツール内容も履歴を取得するまで利用不可と表示します。古い Session に `session_show_thinking` がない場合、Host はプロバイダーの思考表示を無効にします。

Release 2 へのアップグレードでは、`wippy/llm` 0.5.31、`wippy/agent` 0.5.18、Session 0.9.0 を固定し、アプリを Web Host 1.0.75 を配信する facade リリースへ移行します。Session と Host はどちらを先に移行してもかまいません。Web Host 1.0.75 と Session 0.8.x の組み合わせでは、プロバイダーの思考は表示されません。Web Host 1.0.74 と Session 0.9.0 の組み合わせでは、思考のチャンクとフィールドは無視されます。`session_show_thinking` と `details_viewer_check` は、Web Host 1.0.75 がアプリを配信した後、最後に有効にします。

Session 0.9.0 は `SESSION_SHOW_TOOL_DETAILS` を読み取りません。この環境変数を設定していたアプリは、代わりにパッケージパラメーター `session_show_tool_details` を設定する必要があります。Session 0.8.x もこのパラメーターを読み取るため、アップグレード前に切り替えられます。

Release 2 のロールバックでは、最初に `session_show_thinking: none` と `details_viewer_check: false` で設定を無効にします。次に facade を Web Host 1.0.74 を配信するリリースへ戻し、`@wippy-fe/*` の依存関係を `^0.0.74` に戻して、フロントエンドをクリーンビルドします。その後、ロックハッシュを使って Session 0.8.2、`wippy/agent` 0.5.17、`wippy/llm` 0.5.30 を固定します。

以下のデプロイとロールバックの順序は Release 1 用です。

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
