---
title: "会话"
description: "Release 1 和 Release 2 的工具详情、思考展示、查看者检查和兼容性。"
---

# 会话

## 工具调用详情

Release 1 在 Session 0.8.0 和 Web Host 1.0.74 中提供工具调用详情。启用工具审批时，请使用 Agent 0.5.17。Release 2 在 Session 0.9.0、Web Host 1.0.75（npm 包 0.0.75，包括新的 `@wippy-fe/thinking`）、`wippy/llm` 0.5.31 和 `wippy/agent` 0.5.18 中添加提供商思考展示和查看者检查。

请在 `wippy/session` 依赖上设置要求。Host 从 `GET /api/v1/sessions/capabilities` 读取设置，没有单独的 facade 设置。

| 要求 | 环境变量 | 默认值 | 值 |
|---|---|---|---|
| `session_show_tool_details` | 无 | `none` | `none`, `summary`, `full` |
| `session_show_thinking` | 无 | `none` | `none`, `summary`, `full` |
| `session_thinking_stream` | 无 | `live` | `live`, `after_step` |
| `details_viewer_check` | 无 | `false` | `true`, `false` |
| `tool_approval_enforcement` | `SESSION_TOOL_APPROVAL_ENFORCEMENT` | `enforce` | `enforce`, `off` |

对于 `session_show_tool_details`，布尔值 `true` 和字符串 `"true"` 按 `full` 读取。`false` 和 `"false"` 按 `none` 读取。未设置时使用 `none`，不记录警告。空值或无效值使用 `none`，并在解析时记录一次警告。值区分大小写，不会去除空格。对于 `tool_approval_enforcement`，除 `off` 外的所有值都按 `enforce` 读取。

可见性、思考流和查看者检查设置是注册表参数。它们没有环境变量。请在 Session 依赖的 `parameters:` 中设置，或使用 `-o wippy.session:<name>:default=<value>`。

`session_show_thinking` 使用与 `session_show_tool_details` 相同的解析规则。`none` 不发送思考内容。`summary` 发送标签和时长。`full` 可以发送提供商的可读文本。智能体和会话限制可以降低级别。

未设置 `session_thinking_stream` 时使用 `live`。空值或无效值，包括布尔值，使用 `after_step`，并在解析时记录一次 WARN。`after_step` 在步骤运行期间只发送标记，通过历史记录返回已遮蔽的文本。

未设置 `details_viewer_check` 时使用 `false`。布尔值 `true` 或字符串 `"true"` 启用检查。`false` 或 `"false"` 关闭检查。其他已设置的值，包括空字符串，均启用检查，并在解析时记录一次 WARN。YAML null 视为未设置；CLI 字符串 `"null"` 是无效值。所有设置字符串都区分大小写，不会去除空格。

```yaml
- name: dep.wippy.session
  kind: ns.dependency
  component: wippy/session
  parameters:
    - name: session_show_tool_details
      value: full
```

应用设置限制 `arguments`、`result`、`error` 和 `timing`。智能体特征 `wippy.session.traits:call_details`、工具的 `meta.display` 和会话的 `config.call_details` 可以降低各部分的级别。最低级别生效。读取时同时应用保存时和当前的限制，并合并两组掩码。提高上限或移除敏感标记不会公开旧内容。没有有效可见性戳的行不公开详情内容。

| 级别 | 用户可见的内容 |
|---|---|
| `none` | 没有详情内容。公开调用的状态仍然可见。 |
| `summary` | 根据已遮蔽的参数或结果生成一行摘要。错误显示 `The tool failed`。可以显示执行时长。 |
| `full` | 已遮蔽的完整值和有大小限制的预览。可以显示执行时长。 |

执行时长不包括等待审批的时间。

等待审批的原生卡片始终显示已遮蔽的参数预览，即使级别为 `none`。决定后应用常规限制。存储和模型上下文保留完整原始值。显示限制只影响用户和客户端收到的数据。模型仍可能在回答中重复隐藏值。请参阅[工具作者设置](./agents.md#tool-detail-display)。

### REST 历史记录客户端

请检查能力信息中的 `call_details: 1`。函数行和委托行包含 `details.arguments`、`details.result`、`details.error` 和 `details.timing`。每个描述符的结构如下：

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

`availability` 为 `available`、`restricted`、`not_captured` 或 `pending`。在 `none` 级别，`summary` 和 `preview` 为 null，`has_full` 为 false，`masked_paths` 为空。已捕获的 JSON null 可以是 `available`，与缺失值不同。`preview.value` 限制为 8192 个 UTF-8 字节，容器深度限制为 6。`cut` 列出被缩短的路径。`numbers` 列出以精确字符串表示的数字路径。

请更新读取原始调用 `data` 或 `metadata.result` 的客户端，包括管理用历史记录视图。使用 `details` 判断应显示的内容。为保持兼容，这些字段仍然存在，但不再返回不受限制的原始值。在 `full` 级别，`data` 包含已遮蔽的参数 JSON 文本，`metadata.result` 包含已遮蔽的原生 JSON 结果或失败值。低于相应级别时，字段为 null。完整值不会裁剪到预览大小。助手回答的 `data` 不变。

历史响应和投影行包含 `details_revision`。`latest_message` 使用相同过滤规则。私有调用没有客户端行或事件。对于因审批原因而未运行的调用，客户端根据审批状态生成说明，不会收到作为错误文本的已存储模型指令。

### 提供商思考

客户端为每个模型步骤显示一个思考框，并按顺序与工具行排列。思考数据块包含 `type: "thinking"`、`session_id`、`response_id` 和 `details_revision`。`response_id` 标识模型步骤，不是用户消息或工具调用。使用历史行顶层的 `response_id` 匹配实时思考框。

Session 生成 `state: "started"` 和 `state: "finished"` 标记。文本增量使用 `content`，也可以包含 `kind`。结束标记包含 `duration_ms` 和 `outcome`（`completed`、`stopped` 或 `error`）。标记不含文本。多个提供商块共用一对标记。没有思考证据的步骤没有标记。应用设置 `none` 会阻止所有思考数据块。

REST 助手行通过 `details.thinking` 返回与工具描述符相同的字段。只有 `full` 且 `available` 时才添加完整的已遮蔽文本 `details.thinking.text`。`summary` 只返回标签和时长。`none` 不返回内容。确认提供商未公开思考时使用 `provider_withheld`；未捕获时使用 `not_captured`。思考使用 `masked_paths: []`，历史记录中没有 `pending` 状态。助手的 `data` 仍是回答。REST 不公开内部 `metadata.thinking` 或提供商重放块。

`metadata.reasoning` 只包含 `duration_ms` 和 `kind`。类型为 `summary`、`text`、`progress`、`withheld` 和 `none`。未测量的时长为 null。时长表示观察到的思考区间，不是提供商 CPU 时间或计费时间。不含内容的 reasoning 可以在任意级别保留。

能力信息保留 `call_details: 1`，并添加 `session_show_thinking`、配置的 `session_thinking_stream`、`thinking_stream` 和 `details_viewer_check`。只有应用思考级别为 `full`、模式为 `live` 且查看者检查关闭时，`thinking_stream` 才为 true。实时文本还要求步骤的有效级别为 `full`。缺少思考能力信息表示关闭。会话读取通过 `session.details.thinking` 返回上限；行描述符可以更低。历史、行、会话读取和数据块均包含 `details_revision`。新修订使已加载或排队的详情内容失效。

使用 `after_step` 时，Session 先合并思考数据块，再遮蔽文本。会话中工具参数或结果的敏感字符串若在文本中完全出现，会替换为 `[hidden: sensitive]`。范围包括之前的轮次和私有工具。保存时和当前的标记都生效，包括输入模式的 `writeOnly`。已标记的对象和数组提供其后代字符串。文本遮蔽只使用至少四个 Unicode 码点的字符串。匹配区分大小写，不做规范化。重叠或相邻的匹配合并为一个隐藏区间。超过 10 000 次匹配会隐藏全文。

REST 在两种流模式下都遮蔽完整捕获文本。`live` 中的实时文本不遮蔽。跨传输数据块拆分的值会在合并后被遮蔽。模型改写、在生成文本中拆分或转述的值不会被遮蔽。系统没有自动秘密检测器。

仅有思考，没有回答、工具调用、行为轮次或终结性制品展示的步骤，不会创建助手行、可见性戳或 reasoning 记录。实时文本可能已经显示，但重新加载后无法恢复。`after_step` 为该步骤发送标记，不返回最终文本。

### 查看者检查 :id=viewer-check

启用 `details_viewer_check` 后，Session 使用已认证读者的 actor 和 scope，对每个投影 REST 行的各部分进行检查：

```lua
security.can("session.details.read", "session:<id>", {
    part = part,
    agent_id = agent_id,
    tool_id = tool_id,
    viewer_is_owner = viewer_is_owner,
})
```

调用行的 `part` 为 `arguments`、`result`、`error` 或 `timing`；助手行为 `thinking`。`agent_id` 是该行的智能体。`tool_id` 是工具注册表 ID；思考部分没有此 ID。缺失 ID 会被省略，因此策略看到的是缺失字段（`nexists`）。`viewer_is_owner` 比较读者 actor ID 与会话用户 ID。

拒绝、返回或抛出的错误，以及 actor 缺失，都会将该部分降为 `none`。允许结果不会提高保存时或当前的限制。决定只在同一请求、同一会话和相同参数组合内缓存。检查不授予会话访问权限，也不扩大所有者访问范围。投影的 `latest_message` 和其他返回详情的 REST 路径也受检查。

实时事件只携带描述符，即使级别为 `full` 且状态为 `available`。`summary` 和 `preview` 为 null，`has_full` 为 false，`masked_paths` 为空。思考文本和错误文本被省略；时长为 null。待审批的已遮蔽预览保留同意例外。思考实际使用 `after_step` 交付，发送不含内容的标记，结束时长为 null。能力信息报告 `thinking_stream: false`，同时保留配置的流模式。打开工具行或思考框会加载已检查的 REST 历史记录。

每次历史读取写入一条结构化 INFO 记录，logger 为 `session.details.audit`，消息为 `history read`。字段只有 `reader_id`、`session_id`、`details_revision`、`rows` 和 `at`（UTC RFC 3339）。`rows` 是过滤私有行后返回的行数，包括零。不记录内容或部分名称，也不表示读者打开了哪个框。在 Session 0.9.0 中，日志失败不会导致读取失败。从 Session 0.9.1 起，如果无法写入记录，读取会以 HTTP 500 失败，且不返回历史。关闭检查时不写记录。仅投影最新行不属于历史读取审计。

### 升级和回滚

Release 2 使用 Session 0.9.0、Web Host 1.0.75（npm 包 0.0.75）、`wippy/llm` 0.5.31 和 `wippy/agent` 0.5.18。启用 `details_viewer_check` 前，先部署能加载已检查详情的 Host。Web Host 1.0.74 及更早版本在启用检查时，会将获准的实时工具内容显示为不可用，直到读取历史记录。使用旧版 Session 时，如果缺少 `session_show_thinking`，Host 会保持关闭提供商思考展示。

升级到 Release 2 时，锁定 `wippy/llm` 0.5.31、`wippy/agent` 0.5.18 和 Session 0.9.0，并将应用迁移到提供 Web Host 1.0.75 的 facade 版本。Session 和 Host 可以按任意顺序迁移。Web Host 1.0.75 与 Session 0.8.x 配合时不显示提供商思考内容。Web Host 1.0.74 与 Session 0.9.0 配合时忽略思考分块和字段。等 Web Host 1.0.75 为应用提供服务后，最后启用 `session_show_thinking` 和 `details_viewer_check`。

Session 0.9.0 不再读取 `SESSION_SHOW_TOOL_DETAILS`。设置过此环境变量的应用必须改用包参数 `session_show_tool_details`。Session 0.8.x 也读取此参数，因此应用可以在升级前切换。

回滚 Release 2 时，先用 `session_show_thinking: none` 和 `details_viewer_check: false` 关闭设置。然后将 facade 回退到提供 Web Host 1.0.74 的版本，将所有 `@wippy-fe/*` 依赖回退到 `^0.0.74`，并对前端执行干净的重新构建。之后使用各自的锁定哈希，将 Session 锁定到 0.8.2、`wippy/agent` 锁定到 0.5.17、`wippy/llm` 锁定到 0.5.30。

以下部署和回滚顺序适用于 Release 1。

请先部署 Web Host 1.0.74，再部署 Session 0.8.0，最后部署 Agent 0.5.17。在聊天之外显示已存储调用值的应用，必须设置 `session_show_tool_details: full` 才能继续查看获准的值。私有工具和敏感字段仍然隐藏。

回滚时，请先将 Agent 固定到 0.5.16，再将 Session 固定到 0.7.4，然后重新构建使用方。Session 0.7.4 会忽略保存的详情戳。回滚会移除泄露修复、私有工具规则和 `all_strict` 拒绝规则，也会失去 Release 1 的显示保证。回滚会降低安全性。

## 工具审批设置

只有设置为 `enforce` 且当前智能体具有审批特征时，原生审批才生效。`off` 跳过审批关卡并记录跳过的检查，但保留特征验证、已保存的启用状态和产物隔离。无效的特征选项，包括未知键，会在调用模型前以 `tool_approval_config_invalid` 结束轮次。

```yaml
traits:
  - id: wippy.session.traits:tool_approval
    context:
      require: marked
      approve_all: "off"
      timeout_seconds: 900
      max_requests_per_turn: 10
```

| 选项 | 默认值 | 值 |
|---|---|---|
| `require` | `marked` | `marked`, `all`, `all_strict` |
| `approve_all` | `off` | `off`, `batch`, `tool`, `session` |
| `timeout_seconds` | 900 | 30 至 3600 |
| `max_requests_per_turn` | 10 | 1 至 50 |
