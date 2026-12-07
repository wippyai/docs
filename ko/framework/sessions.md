---
title: "세션"
description: "Release 1 도구 세부 정보, 승인 규칙, 호환성."
---

# 세션

## 도구 호출 세부 정보

Release 1은 Session 0.8.0과 Web Host 1.0.74에서 도구 호출 세부 정보를 제공합니다. 도구 승인이 활성화된 경우 Agent 0.5.17을 사용하세요. 사고 과정 표시, `thinking_display`, 열람자 검사는 Release 2 기능이며 Release 1에서는 사용할 수 없습니다.

`wippy/session` 의존성에 요구 사항을 설정합니다. Host는 `GET /api/v1/sessions/capabilities`에서 설정을 읽습니다. 별도의 facade 설정은 없습니다.

| 요구 사항 | 환경 변수 | 기본값 | 값 |
|---|---|---|---|
| `session_show_tool_details` | `SESSION_SHOW_TOOL_DETAILS` | `none` | `none`, `summary`, `full` |
| `tool_approval_enforcement` | `SESSION_TOOL_APPROVAL_ENFORCEMENT` | `enforce` | `enforce`, `off` |

`session_show_tool_details`에서 불리언 `true`와 문자열 `"true"`는 `full`로 읽습니다. `false`와 `"false"`는 `none`으로 읽습니다. 값이 없으면 경고 없이 `none`을 사용합니다. 빈 값이나 잘못된 값은 `none`을 사용하고 파싱할 때 경고를 한 번 기록합니다. 대소문자를 구분하고 공백을 제거하지 않습니다. `tool_approval_enforcement`는 `off` 이외의 값을 모두 `enforce`로 읽습니다.

```yaml
- name: dep.wippy.session
  kind: ns.dependency
  component: wippy/session
  parameters:
    - name: session_show_tool_details
      value: full
```

앱 설정은 `arguments`, `result`, `error`, `timing`의 상한입니다. 에이전트의 `wippy.session.traits:call_details`, 도구의 `meta.display`, 세션의 `config.call_details`는 각 수준을 낮출 수 있습니다. 가장 낮은 수준을 적용합니다. 읽을 때 저장된 제한과 현재 제한을 모두 적용하고 두 마스크 목록을 합칩니다. 상한을 높이거나 민감 표시를 제거해도 이전 내용은 공개되지 않습니다. 유효한 표시 스탬프가 없는 행은 세부 내용을 공개하지 않습니다.

| 수준 | 사용자에게 보이는 내용 |
|---|---|
| `none` | 세부 내용이 없습니다. 공개 호출의 상태는 계속 표시됩니다. |
| `summary` | 마스킹된 인자나 결과로 만든 한 줄입니다. 오류에는 `The tool failed`를 표시합니다. 실행 시간을 표시할 수 있습니다. |
| `full` | 마스킹된 전체 값과 크기가 제한된 미리 보기입니다. 실행 시간을 표시할 수 있습니다. |

실행 시간에는 승인을 기다리는 시간이 포함되지 않습니다.

대기 중인 기본 승인 카드는 `none`에서도 마스킹된 인자 미리 보기를 표시합니다. 결정 후에는 일반 제한을 적용합니다. 저장소와 모델 컨텍스트는 전체 원본 값을 유지합니다. 표시 제한은 사용자와 클라이언트가 받는 데이터에만 적용됩니다. 모델은 숨긴 값을 답변에 다시 쓸 수 있습니다. [도구 작성자 설정](./agents.md#tool-detail-display)을 참조하세요.

### REST 기록을 읽는 클라이언트

기능 정보에서 `call_details: 1`을 확인하세요. 함수 및 위임 행에는 `details.arguments`, `details.result`, `details.error`, `details.timing`이 있습니다. 각 설명자의 구조는 다음과 같습니다.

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

`availability`는 `available`, `restricted`, `not_captured`, `pending` 중 하나입니다. `none`에서 `summary`와 `preview`는 null이고 `has_full`은 false이며 `masked_paths`는 비어 있습니다. 수집된 JSON null은 `available`일 수 있으며 누락된 값과 다릅니다. `preview.value`는 UTF-8 8192바이트와 컨테이너 깊이 6으로 제한됩니다. `cut`은 축약한 경로를 나타냅니다. `numbers`는 정확한 문자열로 표현한 숫자의 경로를 나타냅니다.

관리자 기록 화면을 포함하여 원시 호출 `data`나 `metadata.result`를 읽는 클라이언트를 업데이트하세요. 표시할 내용은 `details`로 판단합니다. 두 필드는 호환성을 위해 유지되지만 제한 없는 원시 값을 반환하지 않습니다. `full`에서 `data`는 마스킹된 인자 JSON 텍스트이고 `metadata.result`는 마스킹된 기본 JSON 결과 또는 실패 값입니다. 해당 수준보다 낮으면 null입니다. 전체 값은 미리 보기 크기로 자르지 않습니다. 어시스턴트 답변의 `data`는 바뀌지 않습니다.

기록 응답과 투영된 행에는 `details_revision`이 있습니다. `latest_message`에도 같은 필터를 적용합니다. 비공개 호출에는 클라이언트 행이나 이벤트가 없습니다. 승인 사유로 실행되지 않은 호출은 클라이언트가 승인 상태를 바탕으로 안내문을 만듭니다. 저장된 모델 지시를 오류 텍스트로 받지 않습니다.

### 업그레이드와 롤백

Web Host 1.0.74, Session 0.8.0, Agent 0.5.17 순서로 배포하세요. 채팅 밖에서 저장된 호출 값을 표시하는 앱은 허용된 값을 계속 보려면 `session_show_tool_details: full`을 설정해야 합니다. 비공개 도구와 민감 필드는 계속 숨겨집니다.

롤백할 때는 먼저 Agent를 0.5.16으로 고정하고 Session을 0.7.4로 고정한 다음 소비 측을 다시 빌드합니다. Session 0.7.4는 저장된 세부 정보 스탬프를 무시합니다. 롤백하면 유출 수정, 비공개 도구 규칙, `all_strict` 거부가 사라집니다. Release 1의 표시 보장도 사라집니다. 보안 수준을 낮추는 작업으로 취급하세요.

## 도구 승인 설정

기본 승인은 `enforce`가 설정되고 활성 에이전트에 승인 트레이트가 있을 때만 활성화됩니다. `off`는 승인 검사를 건너뛰고 건너뛴 검사를 기록합니다. 트레이트 검증, 저장된 활성화 상태, 아티팩트 격리는 유지합니다. 알 수 없는 키를 포함한 잘못된 트레이트 옵션은 모델 호출 전에 `tool_approval_config_invalid`로 턴을 종료합니다.

```yaml
traits:
  - id: wippy.session.traits:tool_approval
    context:
      require: marked
      approve_all: "off"
      timeout_seconds: 900
      max_requests_per_turn: 10
```

| 옵션 | 기본값 | 값 |
|---|---|---|
| `require` | `marked` | `marked`, `all`, `all_strict` |
| `approve_all` | `off` | `off`, `batch`, `tool`, `session` |
| `timeout_seconds` | 900 | 30 부터 3600 |
| `max_requests_per_turn` | 10 | 1 부터 50 |
