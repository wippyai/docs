---
title: "会话"
description: "Release 1 工具详情、审批规则和兼容性。"
---

# 会话

## 工具调用详情

Release 1 在 Session 0.8.0 和 Web Host 1.0.74 中提供工具调用详情。启用工具审批时，请使用 Agent 0.5.17。思考展示、`thinking_display` 和查看者检查属于 Release 2，在 Release 1 中不可用。

请在 `wippy/session` 依赖上设置要求。Host 从 `GET /api/v1/sessions/capabilities` 读取设置，没有单独的 facade 设置。

| 要求 | 环境变量 | 默认值 | 值 |
|---|---|---|---|
| `session_show_tool_details` | `SESSION_SHOW_TOOL_DETAILS` | `none` | `none`, `summary`, `full` |
| `tool_approval_enforcement` | `SESSION_TOOL_APPROVAL_ENFORCEMENT` | `enforce` | `enforce`, `off` |

对于 `session_show_tool_details`，布尔值 `true` 和字符串 `"true"` 按 `full` 读取。`false` 和 `"false"` 按 `none` 读取。未设置时使用 `none`，不记录警告。空值或无效值使用 `none`，并在解析时记录一次警告。值区分大小写，不会去除空格。对于 `tool_approval_enforcement`，除 `off` 外的所有值都按 `enforce` 读取。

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

### 升级和回滚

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
