---
title: "세션"
description: "Release 1과 Release 2의 도구 세부 정보, 사고 과정, 열람자 검사와 호환성."
---

# 세션

## 도구 호출 세부 정보

Release 1은 Session 0.8.0과 Web Host 1.0.74에서 도구 호출 세부 정보를 제공합니다. 도구 승인이 활성화된 경우 Agent 0.5.17을 사용하세요. Release 2는 Session 0.9.0, Web Host 1.0.75(새 `@wippy-fe/thinking`을 포함한 npm 패키지 0.0.75), `wippy/llm` 0.5.31, `wippy/agent` 0.5.18에서 공급자 사고 과정과 열람자 검사를 추가합니다.

`wippy/session` 의존성에 요구 사항을 설정합니다. Host는 `GET /api/v1/sessions/capabilities`에서 설정을 읽습니다. 별도의 facade 설정은 없습니다.

| 요구 사항 | 환경 변수 | 기본값 | 값 |
|---|---|---|---|
| `session_show_tool_details` | 없음 | `none` | `none`, `summary`, `full` |
| `session_show_thinking` | 없음 | `none` | `none`, `summary`, `full` |
| `session_thinking_stream` | 없음 | `live` | `live`, `after_step` |
| `details_viewer_check` | 없음 | `false` | `true`, `false` |
| `tool_approval_enforcement` | `SESSION_TOOL_APPROVAL_ENFORCEMENT` | `enforce` | `enforce`, `off` |

`session_show_tool_details`에서 불리언 `true`와 문자열 `"true"`는 `full`로 읽습니다. `false`와 `"false"`는 `none`으로 읽습니다. 값이 없으면 경고 없이 `none`을 사용합니다. 빈 값이나 잘못된 값은 `none`을 사용하고 파싱할 때 경고를 한 번 기록합니다. 대소문자를 구분하고 공백을 제거하지 않습니다. `tool_approval_enforcement`는 `off` 이외의 값을 모두 `enforce`로 읽습니다.

표시 수준, 사고 과정 스트림, 열람자 검사 설정은 레지스트리 매개변수입니다. 환경 변수는 없습니다. Session 의존성의 `parameters:` 또는 `-o wippy.session:<name>:default=<value>`로 설정합니다.

`session_show_thinking`은 `session_show_tool_details`와 같은 파싱 규칙을 사용합니다. `none`에서는 사고 과정 내용을 보내지 않습니다. `summary`에서는 레이블과 시간을 보냅니다. `full`에서는 공급자의 읽을 수 있는 텍스트를 보낼 수 있습니다. 에이전트와 세션 제한은 수준을 낮출 수 있습니다.

`session_thinking_stream`이 없으면 `live`를 사용합니다. 빈 값이나 불리언을 포함한 잘못된 값은 `after_step`을 사용하고 파싱할 때 WARN을 한 번 기록합니다. `after_step`은 단계 중에 마커만 보내고 기록을 통해 마스킹된 텍스트를 전달합니다.

`details_viewer_check`가 없으면 `false`를 사용합니다. 불리언 `true` 또는 문자열 `"true"`는 검사를 켭니다. `false` 또는 `"false"`는 검사를 끕니다. 빈 문자열을 포함한 다른 설정값은 검사를 켜고 파싱할 때 WARN을 한 번 기록합니다. YAML null은 미설정으로 처리하며 CLI 문자열 `"null"`은 잘못된 값입니다. 모든 설정 문자열은 대소문자를 구분하고 공백을 제거하지 않습니다.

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

### 공급자 사고 과정

클라이언트는 모델 단계마다 사고 과정 상자를 하나 표시하고 도구 행과 순서대로 배치합니다. 사고 과정 청크에는 `type: "thinking"`, `session_id`, `response_id`, `details_revision`이 있습니다. `response_id`는 사용자 메시지나 도구 호출이 아닌 모델 단계를 식별합니다. 기록 행의 최상위 `response_id`로 실시간 상자와 연결합니다.

Session은 `state: "started"`와 `state: "finished"` 마커를 만듭니다. 텍스트 델타는 `content`를 사용하며 `kind`를 포함할 수 있습니다. 종료에는 `duration_ms`와 `outcome`(`completed`, `stopped`, `error`)이 있습니다. 마커에는 텍스트가 없습니다. 공급자 블록이 여러 개여도 마커는 한 쌍입니다. 사고 과정의 근거가 없는 단계에는 마커가 없습니다. 앱 설정 `none`은 모든 사고 과정 청크를 차단합니다.

REST 어시스턴트 행은 도구 설명자 필드를 가진 `details.thinking`을 반환합니다. `full`과 `available`일 때만 전체 마스킹 텍스트를 `details.thinking.text`에 추가합니다. `summary`는 레이블과 시간만 반환합니다. `none`은 내용을 반환하지 않습니다. 공급자가 생략한 사실이 확인되면 `provider_withheld`, 수집하지 않았으면 `not_captured`입니다. 사고 과정은 `masked_paths: []`이며 기록에 `pending` 상태는 없습니다. 어시스턴트의 `data`는 답변으로 유지됩니다. REST는 내부 `metadata.thinking`이나 공급자 재생 블록을 노출하지 않습니다.

`metadata.reasoning`에는 `duration_ms`와 `kind`만 있습니다. 종류는 `summary`, `text`, `progress`, `withheld`, `none`입니다. 측정하지 않은 시간은 null입니다. 시간은 관찰한 사고 구간이며 공급자 CPU 시간이나 청구 시간이 아닙니다. 내용을 담지 않는 reasoning은 모든 수준에서 남을 수 있습니다.

기능 정보는 `call_details: 1`을 유지하고 `session_show_thinking`, 설정된 `session_thinking_stream`, `thinking_stream`, `details_viewer_check`를 추가합니다. `thinking_stream`은 앱 사고 과정이 `full`이고 모드가 `live`이며 열람자 검사가 꺼졌을 때만 true입니다. 실시간 텍스트에는 단계의 유효 수준 `full`도 필요합니다. 사고 과정 기능 정보가 없으면 꺼진 상태입니다. 세션 읽기의 `session.details.thinking`은 상한이며 행 설명자는 더 낮을 수 있습니다. 기록, 행, 세션 읽기, 청크에는 `details_revision`이 있습니다. 새 리비전은 로드했거나 전송 대기 중인 세부 내용을 무효화합니다.

`after_step`에서 Session은 청크를 합친 후 마스킹합니다. 세션 전체의 도구 인수나 결과에서 민감한 문자열과 정확히 일치하는 부분은 `[hidden: sensitive]`로 바뀝니다. 이전 턴과 비공개 도구의 값도 포함합니다. 입력 스키마의 `writeOnly`를 포함한 저장 당시와 현재의 표시를 적용합니다. 표시된 객체와 배열은 하위 문자열을 제공합니다. Unicode 코드 포인트가 네 개 이상인 문자열만 텍스트 마스킹에 사용합니다. 일치는 대소문자를 구분하고 정규화하지 않습니다. 겹치거나 맞닿은 일치는 하나의 숨김 구간이 됩니다. 일치가 10 000개를 넘으면 전체 텍스트를 숨깁니다.

REST는 두 스트림 모드에서 전체 수집 내용을 마스킹합니다. `live`의 실시간 텍스트는 마스킹하지 않습니다. 전송 청크 사이에 나뉜 값은 합친 뒤 마스킹합니다. 모델이 다시 쓰거나 생성 텍스트에서 나누거나 바꾸어 표현한 값은 마스킹하지 않습니다. 비밀 값 자동 탐지기는 없습니다.

사고 과정만 있고 답변, 도구 호출, 동작 라운드, 최종 아티팩트 표시가 없는 단계는 어시스턴트 행, 표시 스탬프, reasoning 기록을 만들지 않습니다. 실시간 텍스트가 보였어도 새로 고침 뒤 복원할 수 없습니다. `after_step`은 해당 단계의 마커만 보내며 최종 텍스트를 전달하지 않습니다.

### 열람자 검사 :id=viewer-check

`details_viewer_check`가 켜지면 Session은 인증된 열람자의 액터와 범위로 투영된 각 REST 행의 각 부분을 검사합니다.

```lua
security.can("session.details.read", "session:<id>", {
    part = part,
    agent_id = agent_id,
    tool_id = tool_id,
    viewer_is_owner = viewer_is_owner,
})
```

`part`는 호출 행에서 `arguments`, `result`, `error`, `timing`이며 어시스턴트 행에서는 `thinking`입니다. `agent_id`는 행의 에이전트입니다. `tool_id`는 도구 레지스트리 ID이며 사고 과정에는 없습니다. 없는 ID는 생략하므로 정책은 누락 필드로 봅니다(`nexists`). `viewer_is_owner`는 열람자 액터 ID와 세션 사용자 ID를 비교합니다.

거부, 반환되거나 발생한 오류, 액터 누락은 해당 부분을 `none`으로 낮춥니다. 허용은 저장 당시나 현재의 제한을 높이지 않습니다. 결정은 같은 요청과 세션 내의 같은 인수에 대해서만 캐시합니다. 검사는 세션 접근 권한을 부여하거나 소유자 접근을 넓히지 않습니다. 투영된 `latest_message`와 세부 정보를 반환하는 다른 REST 경로에도 적용합니다.

실시간 이벤트는 `full`과 `available`에서도 설명자만 담습니다. `summary`와 `preview`는 null, `has_full`은 false이며 `masked_paths`는 비어 있습니다. 사고 과정과 오류 텍스트는 생략하고 시간은 null입니다. 대기 중인 승인의 마스킹 미리보기는 동의 예외를 유지합니다. 사고 과정은 내용 없는 마커와 null 종료 시간을 보내는 유효 `after_step`을 사용합니다. 기능 정보는 설정 모드를 유지하며 `thinking_stream: false`를 알립니다. 도구 행이나 사고 과정 상자를 열면 검사된 REST 기록을 읽습니다.

각 기록 읽기는 로거 `session.details.audit`와 메시지 `history read`로 구조화된 INFO 기록 하나를 남깁니다. 필드는 `reader_id`, `session_id`, `details_revision`, `rows`, `at`(UTC RFC 3339)뿐입니다. `rows`는 비공개 행을 제외한 반환 행 수이며 0도 포함합니다. 내용이나 부분 이름은 기록하지 않고 어떤 상자를 열었는지도 표시하지 않습니다. Session 0.9.0에서는 로깅 실패로 읽기가 실패하지 않습니다. Session 0.9.1부터는 감사 기록을 쓸 수 없으면 읽기가 HTTP 500으로 실패하고 기록을 반환하지 않습니다. 검사가 꺼지면 기록하지 않습니다. 투영된 최신 행 하나만 읽는 것은 기록 읽기 감사가 아닙니다.

### 업그레이드와 롤백

Release 2에는 Session 0.9.0, Web Host 1.0.75(npm 패키지 0.0.75), `wippy/llm` 0.5.31, `wippy/agent` 0.5.18를 사용합니다. `details_viewer_check`를 켜기 전에 검사된 세부 정보를 로드하는 Host를 배포합니다. Web Host 1.0.74 이하에서는 검사가 켜지면 허용된 실시간 도구 내용도 기록을 읽을 때까지 사용할 수 없는 것으로 표시합니다. 이전 Session에 `session_show_thinking`이 없으면 Host는 공급자 사고 과정을 끈 상태로 둡니다.

Release 2로 업그레이드하려면 `wippy/llm` 0.5.31, `wippy/agent` 0.5.18, Session 0.9.0을 고정하고 앱을 Web Host 1.0.75를 제공하는 facade 릴리스로 옮깁니다. Session과 Host는 어느 쪽을 먼저 옮겨도 됩니다. Web Host 1.0.75와 Session 0.8.x를 함께 사용하면 공급자 사고 과정이 표시되지 않습니다. Web Host 1.0.74와 Session 0.9.0을 함께 사용하면 사고 과정 청크와 필드는 무시됩니다. Web Host 1.0.75가 앱을 제공한 뒤 마지막으로 `session_show_thinking`과 `details_viewer_check`를 켭니다.

Session 0.9.0은 더 이상 `SESSION_SHOW_TOOL_DETAILS`를 읽지 않습니다. 이 환경 변수를 설정했던 앱은 대신 패키지 매개변수 `session_show_tool_details`를 설정해야 합니다. Session 0.8.x도 이 매개변수를 읽으므로 업그레이드 전에 전환할 수 있습니다.

Release 2를 롤백하려면 먼저 `session_show_thinking: none`과 `details_viewer_check: false`로 설정을 끕니다. 그런 다음 facade를 Web Host 1.0.74를 제공하는 릴리스로 되돌리고 `@wippy-fe/*` 의존성을 `^0.0.74`로 되돌린 뒤 프런트엔드를 클린 빌드합니다. 이후 잠금 해시를 사용해 Session 0.8.2, `wippy/agent` 0.5.17, `wippy/llm` 0.5.30을 고정합니다.

다음 배포 및 롤백 순서는 Release 1에 적용됩니다.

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
