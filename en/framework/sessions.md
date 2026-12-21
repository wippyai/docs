---
title: "Sessions"
description: "Configure session input, stable history, checkpoints, live steering, and delivery behavior."
---

# Sessions

The `wippy/session` module owns persistent chat sessions and the policy for
accepting user input. A session blocks new messages during an active turn by
default. Steering lets an enabled session accept input during generation and
apply it before the next model step in the same turn.

## Availability

This page covers `wippy/session` 0.8.0 with Agent 0.5.17 and Web Host 1.0.74.
Steering was introduced in Session 0.6.3. See [Chat Web
Components](../frontend/micro-frontends/chat-web-components.md) for client support.

A new client connected to an older Session server keeps the legacy status-based
sending behavior when `interaction` is absent. An older client connected to a
new Session server can keep using normal chat and Stop, but it does not gain
steering controls or pending-message presentation.

## Setup

Add the module to the project:

```bash
wippy add wippy/session@0.8.0
wippy install
```

## Stable history

Each normal continuation extends the preceding request. The session stores
context where it was sent and replays it unchanged, preserving the provider
prefix for prompt caching and thinking blocks. This requires Agent 0.5.10 and
LLM 0.5.13 or later.

- **Time context:** an agent with `agent_options.turn_context` gets one stored
  time note per turn. The session renders it through `wippy.agent:turn_context`
  and stores it after activation, lifecycle validation and the Stop gate,
  before the model call. The system row carries `metadata.preserve_position = true` and
  `metadata.system_action = "turn_context"`. It follows the user message and
  any activation notes; tool continuations add none. A handoff to a time-aware
  agent adds it only if that turn has none. Retries and reopened sessions replay
  the stored minute. A rendering error fails the turn.
- **Recall:** `response.context_notes` are stored in order as developer rows
  after lifecycle notes and before the step output, with `preserve_position`
  and `memory_ids`. Notes and output commit together. Kept truncated or cancelled
  text keeps its notes; discarded output discards them. Assistant rows no longer
  carry recall IDs or counts.
- **Lifecycle:** `activate` and `before_step` messages must be `developer` or
  `system`. They are positional rows with `metadata.lifecycle_phase` and
  `metadata.system_action = "lifecycle_note"`. Activation notes persist when
  activation runs; before-step notes commit with the output. A binding may
  contribute `memory_ids`, but cannot replace these host metadata fields.
- **Thinking:** assistant rows store `prefix_fingerprint`, `thinking_blocks`,
  `content_positions` when present, and the immutable `generation_checkpoint_id`.
  Each step uses `drop_stale_thinking` and `thinking_is_current` to compare both
  the fingerprint and generation checkpoint. Missing generation metadata is
  stale; changing an anchor's checkpoint does not change its generation. The
  current tool round keeps its blocks for provider handling.
- **Tool rounds:** all calls from a response follow its assistant row, then all
  results follow in the model's call order. Adjacent rows remain separate.
  Developer rows and positional system rows replay in place; other system rows,
  such as agent-change notices, stay out of the prompt.

Model text and lifecycle notes are stored only when they contain a non-space
character. A blank assistant row can hold a tool round's thinking without
creating blank text on the wire. User input with no visible text, files or
attachments is rejected with `empty_message`; attachments can stand alone.

### Deliberate prefix edits

Checkpoints replace earlier history, and agent, tool or trait changes can replace
the system prompt or tool list. Other edits include withdrawing stale tool
results or expired Attention attachments, changing an attached file's rendered
name or size, and adding, deleting or clearing session memory in the system
prompt. Client-injected system/developer rows can arrive before an in-flight
response. Stop can return applied steering to pending; a discarded step loses
its before-step and recall notes. A restored request excerpt and its time note
leave the prompt when the next user turn starts.

These edits restart the cache at the changed prefix and invalidate later
thinking. Rows from older releases may render differently once after upgrading;
missing fingerprints count as stale. Cache reuse remains provider-dependent.

## Checkpoints

With a checkpoint provider configured, the session compares the response's
`tokens.context_tokens` with the effective `token_threshold` using strict `>`.
This is the full current input, including cached input, not cumulative usage
or only uncached `prompt_tokens`. Tool continuations are checked too, before
the next round and model step. LLM context admission can also request compaction
before dispatch; an unsettled tool round cannot be cut.

Options resolve from lowest to highest precedence:

1. Session-wide `token_checkpoint_threshold` (default 50000) and `checkpoint_function_id`.
2. Agent `agent_options.checkpoint`: trait behavior defaults, then explicit agent values.
3. Persisted session `config.checkpoint`.

```yaml
config:
  checkpoint:
    token_threshold: 20000
    model: class:fast
    max_tokens: 3000
```

This is persisted host configuration; start tokens and `_control.config` do not
implicitly accept the map. `enabled: false` disables checkpointing; a nonpositive
threshold disables automatic scheduling. Maps merge recursively and lists replace,
including empty lists. Each queued checkpoint captures its effective options.
A trait checkpoint binding runs before the configured function fallback; both
receive those options. A strict binding failure prevents fallback and state writes.
See [per-agent compaction](./agents.md#behaviors-and-compaction) for trait entry shape.

The default summarizer uses its resolved model's context window, reserves the
output budget and a safety margin, and caps `max_tokens` at the model's output
limit. It reads the previous summary and new conversation, including positional
notes and arguments/results of public, private and delegation calls. Per-value
`max_tool_result_chars` clamps still apply (default 2000).

The conversation uses available input space after fixed sections and output
reservation. An explicit `max_conversation_chars` caps it; the 500000-byte default
applies only when no model window resolves. If fitting this conversation requires
dropping bytes, the checkpoint fails before generation. The duplicate KEY TOOL
RESULTS section keeps the newest `max_tool_results` (default 100), bounded by
`max_tool_results_chars` (default 100000) and remaining space. Dropping these
duplicates alone does not fail a checkpoint: the results remain in the conversation.

The default output budget is 3000 tokens; the summarizer asks for less than that
budget. A summary cut off at `max_tokens` fails. Any checkpoint failure leaves
the previous summary and history anchor unchanged. If the full prompt still fits
the agent's model window with its output reservation, the session sends it and
tries compaction again on the next step. Otherwise the turn fails visibly. Use
a summarizer with enough input capacity or checkpoint earlier.

A checkpoint within a turn retains the originating request at user authority,
followed by the resume note and later messages. The restored request is capped
at 6000 UTF-8 bytes, keeping both ends, and its time note is restored with it.
Attachments are covered by the summary rather than reloaded. A later ordinary
user message starts a new turn; steering cannot replace the active task.

## Input policy

A session may store one persistent override:

```yaml
config:
  input_policy:
    while_running: steer
```

`while_running` accepts `block` or `steer`. The effective policy is resolved
in this order:

1. Temporary override for the active turn.
2. Persistent session override in `config.input_policy`.
3. The active agent's default.
4. `block`.

The `wippy.session.traits:steering` trait sets the active agent default to
`steer`:

```yaml
traits:
  - wippy.session.traits:steering
```

Steering remains opt-in. Agents without this trait and sessions without an
override keep the blocking behavior.

## Agent management tool

The `wippy.session.traits:input_control` trait grants the
`set_session_input_policy` tool:

```yaml
traits:
  - wippy.session.traits:input_control
```

This trait grants control but does not enable steering by itself. The tool has
two arguments:

| Argument | Values | Default | Meaning |
|----------|--------|---------|---------|
| `mode` | `block`, `steer`, `inherit` | Required | Set or remove the override at the selected scope. |
| `scope` | `turn`, `session` | `turn` | Apply the change to this turn or persist it on the session. |

The tool accepts no session ID. It is bound to the calling session and checks
that the calling agent still owns that session. The session validates and
persists the change before the tool reports success. A failed write does not
change the in-memory policy.

Temporary turn overrides clear on completion, Stop, failure, recovery, and
agent handoff. A persistent session override remains until it is changed or
removed with `inherit` at session scope.

## Public interaction state

REST session responses and WebSocket session updates may include:

```ts
interaction?: {
  can_send: boolean
  revision: number
}
```

`can_send` is the committed effective sending state. `revision` increases only
when committed `can_send` changes. Clients should keep explicit `false` values
and ignore lower revisions.

A full REST response without `interaction` means the server uses the older
contract. The client should clear its cached interaction state and use the
legacy session-status behavior. A partial WebSocket update that omits
`interaction` leaves the current value unchanged. A supplied malformed object
also leaves the last valid state unchanged.

Stop is separate from `can_send`. Its availability comes from the existing
session status.

## Steering lifecycle

The server assigns the canonical message ID and persists a steering message
before acknowledging it. Steering messages alone receive input metadata:

```ts
input?: {
  state: "pending" | "applied"
  after_message_id?: string
}
```

Normal idle messages keep their existing metadata. Pending steering is ordered
by persisted `date`, then by server `message_id`. After the current response
and its running tool batch finish, the session builds the next prompt and runs
its pre-step lifecycle work while every steering row is still pending. At the
model dispatch boundary, it changes the complete batch to applied in one
transaction and places those messages after the completed response and tool
results. A failed batch update leaves every row pending and publishes no
applied event.

If the recorded prompt anchor was pruned or is missing, the session inserts the
steering message at the first valid boundary after the checkpoint context. It
does not omit the message. Malformed steering metadata leaves the durable row
in place and fails the apply operation visibly.

If prompt construction, agent loading, or lifecycle work fails before model
dispatch, steering stays pending and the session does not continue by itself.
If the provider fails after dispatch, the steering stays applied because it
already entered the prompt. Later prompt history keeps it.

An event publication failure after a database commit does not roll back the
committed state. REST reads and reconnect refreshes reconstruct that state.

## Stop, recovery, and handoff

Stop is committed before it is acknowledged. If persistence fails, the active
turn continues and the command returns an error. Repeated Stop commands are
idempotent.

If a steering message commits before Stop, it remains pending. If Stop commits
first, a later send is rejected. Stop closes the turn's cancel channel to cancel
in-flight model and tool calls. Streamed text already received is stored with
`metadata.stopped = true`; cancelled calls are stored with status `cancelled`,
and the turn ends idle. Completed tool effects are not undone. With an older
Agent that does not use the cancel channel, Stop takes effect at the next
operation boundary.

The existing Stop supervisor also bounds a stuck operation. If the session has
not stopped after 10 seconds, it requests cancellation of the session process.
After another 10 seconds, it requests termination if the process is still
running. These are process-level safeguards, not a guarantee that an external
provider request or a tool's side effects are cancelled immediately.

Unused steering remains pending after Stop or recovery, ready for the next
user-started turn. A committed tool handoff through `_control.config.agent`
continues the active turn with the new agent after the current tool results
settle, and applies pending steering at its next dispatch. Handoff clears the
temporary policy and recomputes the agent default; the persistent policy remains.
Stop suppresses continuation while preserving a committed agent switch.

Stop also commits a positional developer boundary marking the preceding turn
cancelled. Recovery stores an interruption boundary before accepting input if
the prior turn did not finish. Reopening does not duplicate it. Disconnect,
close, inactivity and capacity retirement let an accepted turn finish;
reconnection cancels pending retirement.

## Delivery confirmation

The client uses the existing WebSocket `request_id` correlation mechanism.
After persisting a message, the server publishes its existing `received` event
on `session:<session_id>:message:<message_id>` with the original `request_id`,
server message ID, text, attachments, and optional `input` metadata. Only a
valid receipt matching the send request confirms delivery. Other receipts
only update history. See [Outgoing messages](../frontend/micro-frontends/chat-web-components.md#outgoing-messages)
for the behavior of the built-in chat.

Stop returns a session `update` with the original `request_id` after committing
its state. Rejections use the existing `error` event with the request ID and
error details. Opening or recovering a session while handling a send must not
confirm that send before the message is persisted.

When steering enters the model prompt, the server publishes `type: "update"`
on the message topic with `message_id` and the changed `input` metadata.
Clients merge this patch into the message and preserve applied state when a
delayed pending receipt arrives. A patch received before its message must not
create an empty chat row.

Older fire and forget transports may retain a random message ID. That legacy
ID has no retry or deduplication meaning.

Admission, validation, and definite database failures return a request-matched
error and write no message. If the database commit succeeds but the
acknowledgement is lost, the row remains durable and appears after refresh. The
client should keep the submitted content and report that delivery was not
confirmed.

To retry, send the same request again: the same `request_id`, text, files and
attachments. The session then acknowledges the stored message and does not store
a second one. The same `request_id` with different content is rejected with
`REQUEST_CONFLICT`. Sending the text again with a new `request_id` creates a new
message.

## Tool call details

Release 1 ships tool call details in Session 0.8.0, with Web Host 1.0.74. With tool approval active, use Agent 0.5.17. Release 2 adds provider thinking and the viewer check in Session 0.9.0, Web Host 1.0.75 (npm packages 0.0.75, including `@wippy-fe/thinking`), `wippy/llm` 0.5.31 and `wippy/agent` 0.5.18.

Set the requirements on the `wippy/session` dependency. The Host reads the settings from `GET /api/v1/sessions/capabilities`. There is no separate facade setting.

| Requirement | Environment variable | Default | Values |
|---|---|---|---|
| `session_show_tool_details` | None | `none` | `none`, `summary`, `full` |
| `session_show_thinking` | None | `none` | `none`, `summary`, `full` |
| `session_thinking_stream` | None | `live` | `live`, `after_step` |
| `details_viewer_check` | None | `false` | `true`, `false` |
| `tool_approval_enforcement` | `SESSION_TOOL_APPROVAL_ENFORCEMENT` | `enforce` | `enforce`, `off` |

For `session_show_tool_details`, boolean `true` and string `"true"` read as `full`. Boolean `false` and string `"false"` read as `none`. An absent value uses `none` without a warning. Empty or invalid values use `none` and log one warning when parsed. Values are case sensitive and are not trimmed. For `tool_approval_enforcement`, any value other than `off` reads as `enforce`.

The visibility, thinking stream and viewer check settings are registry parameters. They have no environment variables. Set them under `parameters:` on the Session dependency, or use `-o wippy.session:<name>:default=<value>`.

`session_show_thinking` uses the same parsing rules as `session_show_tool_details`. At `none`, clients get no thinking content. At `summary`, they get a label and duration. At `full`, they can get readable provider text. Agent and session limits can lower the level.

An absent `session_thinking_stream` uses `live`. Empty or invalid values, including booleans, use `after_step` and log one WARN when parsed. `after_step` sends only markers during the step and delivers masked text through history.

An absent `details_viewer_check` uses `false`. Boolean `true` or string `"true"` enables it. Boolean `false` or string `"false"` disables it. Any other set value, including an empty string, enables it and logs one WARN when parsed. YAML null is absent; the CLI string `"null"` is invalid. All setting strings are case sensitive and are not trimmed.

```yaml
- name: dep.wippy.session
  kind: ns.dependency
  component: wippy/session
  parameters:
    - name: session_show_tool_details
      value: full
```

The app setting limits `arguments`, `result`, `error` and `timing`. Agent trait `wippy.session.traits:call_details`, tool `meta.display` and session `config.call_details` can lower each level. The lowest level wins. Reads apply both the saved and current limits and combine saved and current masks. Raising a limit or removing a sensitive mark does not reveal older content. A row without a valid visibility stamp exposes no detail content.

| Level | What the user can see |
|---|---|
| `none` | No detail content. Public call status remains visible. |
| `summary` | One line built from masked arguments or results. Errors show `The tool failed`. Timing can show execution duration. |
| `full` | Masked full values and a bounded preview. Timing can show execution duration. |

Execution duration excludes time spent waiting for approval.

A pending native approval card always shows a masked argument preview, even at `none`. After the decision, normal limits apply. Storage and model context keep full original values. Display limits affect only what users and clients receive. A model can still repeat a hidden value in its answer. See [tool author settings](./agents.md#tool-detail-display).

### REST history consumers

Check `call_details: 1` in capabilities. Function and delegation rows have `details.arguments`, `details.result`, `details.error` and `details.timing`. Each descriptor has the following shape:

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

`availability` is `available`, `restricted`, `not_captured` or `pending`. At `none`, `summary` and `preview` are null, `has_full` is false and `masked_paths` is empty. A captured JSON null can be `available`. It differs from a missing value. `preview.value` is limited to 8192 UTF-8 bytes and container depth 6. `cut` lists shortened paths. `numbers` lists numbers represented as exact strings.

Update consumers that read raw call `data` or `metadata.result`, including admin history views. Use `details` to decide what to show. The fields remain for compatibility, but no longer return unrestricted raw values. At `full`, `data` contains masked argument JSON text and `metadata.result` contains the masked native JSON result or failure. Below the corresponding level they are null. Full values are not cut to the preview size. Assistant answer `data` is unchanged.

History responses and projected rows carry `details_revision`. `latest_message` uses the same filtering. Private calls have no client row or event. For calls not run for an approval reason, clients use approval state for the note and receive no stored model instruction as error text.

### Provider thinking

Clients render one thinking box per model step, in order with tool rows. Thinking chunks have `type: "thinking"`, `session_id`, `response_id` and `details_revision`. `response_id` identifies the model step, not the user message or tool call. Use the history row's top-level `response_id` to match its live box.

Session creates `state: "started"` and `state: "finished"` markers. Text deltas use `content` and may include `kind`. A finish has `duration_ms` and `outcome` (`completed`, `stopped` or `error`). Markers contain no text. Multiple provider blocks use one marker pair. A step without thinking evidence has no markers. The app setting `none` suppresses all thinking chunks.

REST assistant rows expose `details.thinking` with the tool descriptor fields. A descriptor adds the complete masked `details.thinking.text` only at `full` and `available`. `summary` gives only a label and duration. `none` gives no content. Known provider omission uses `provider_withheld`; missing capture uses `not_captured`. Thinking has `masked_paths: []` and no history `pending` state. Assistant `data` remains the answer. REST never exposes internal `metadata.thinking` or provider replay blocks.

`metadata.reasoning` contains only `duration_ms` and `kind`. The kinds are `summary`, `text`, `progress`, `withheld` and `none`. An unmeasured duration is null. The duration measures the observed thinking interval, not provider CPU or billed time. Content-free reasoning can remain at every level.

Capabilities keep `call_details: 1` and add `session_show_thinking`, configured `session_thinking_stream`, `thinking_stream` and `details_viewer_check`. `thinking_stream` is true only with app thinking `full`, mode `live` and the viewer check off. Live text also needs effective step level `full`. Missing thinking capability means off. Session reads expose the ceiling in `session.details.thinking`; row descriptors can be lower. History, rows, session reads and chunks carry `details_revision`. A newer revision invalidates loaded or queued detail content.

With `after_step`, Session joins thinking chunks before masking. Exact copies of sensitive strings from tool arguments or results anywhere in the session become `[hidden: sensitive]`, including values from earlier turns and private tools. Saved and current marks apply, including input-schema `writeOnly`. Marked objects and arrays contribute string descendants. Only strings with at least four Unicode code points enter text masking. Matching is case sensitive, without normalization. Overlapping or touching matches become one hidden span. More than 10 000 matches hide the whole text.

REST masks the complete capture in both stream modes. Live text in `live` is unmasked. A value split across transport chunks is masked after joining. A value the model rewrites, splits in the generated text or paraphrases is not masked. There is no automatic secret detector.

A step with only thinking and no answer, tool calls, behavior round or terminal artifact presentation creates no assistant row, stamp or reasoning record. Live text may have appeared but cannot return after reload. `after_step` sends markers and no final text for that step.

### Viewer check

With `details_viewer_check` on, Session checks each part of each projected REST row using the authenticated reader's actor and scope:

```lua
security.can("session.details.read", "session:<id>", {
    part = part,
    agent_id = agent_id,
    tool_id = tool_id,
    viewer_is_owner = viewer_is_owner,
})
```

`part` is `arguments`, `result`, `error` or `timing` on a call row, and `thinking` on an assistant row. `agent_id` is the row's agent. `tool_id` is the tool registry ID; thinking has none. Missing IDs are omitted, so policies see a missing field (`nexists`). `viewer_is_owner` compares the reader's actor ID with the session's user ID.

A denial, returned or raised error, or missing actor lowers that part to `none`. An allow never raises saved or current limits. Decisions are cached only within the same request and session for the same argument tuple. The check does not grant session access or broaden owner access. It also covers projected `latest_message` and other REST paths that return details.

Live events carry descriptors only, even at `full` and `available`. `summary` and `preview` are null, `has_full` is false and `masked_paths` is empty. Thinking text and error text are omitted; duration is null. The pending masked approval preview keeps its consent exception. Thinking uses effective `after_step` delivery with content-free markers and a null finish duration. Capabilities report `thinking_stream: false` while retaining the configured stream mode. Opening a tool row or thinking box loads checked REST history.

Each history read writes one structured INFO record with logger `session.details.audit` and message `history read`. It holds exactly `reader_id`, `session_id`, `details_revision`, `rows` and `at` (UTC RFC 3339). `rows` counts returned rows after private-row filtering, including zero. The record contains no content or part names and does not say which box the reader opened. A logging failure does not fail the read. With the check off, Session writes no record. A projected latest row alone is not a history-read audit.

### Known limits of tool call details

- Only trusted app code can change `config.call_details`. There is no owner
  command for it.
- The Keeper session debugger reads stored rows directly. It shows private calls
  and unmasked values, and the display levels and masks of this section do not
  apply to it. Give Keeper access only to people who may see full tool data.
- Dataflow workflows, including the workflow view of a delegated call, do not
  apply the private tool rule, the display levels or the masks. In chat, a
  delegation row keeps the agent change display. A delegation that has an
  approval record shows as an approval row instead.
- A tool cannot mark fields that an approval reviewer must always see. A
  sensitive field stays masked on the approval card too, and the preview limits
  can cut a long value. Keep consent information short and outside the
  sensitive paths.
- There is no "needs sign-in" tool state. A tool that needs the user to sign in
  to an account returns an error, and its row shows Failed.

### Upgrade and rollback

For Release 2, use Session 0.9.0, Web Host 1.0.75 (npm packages 0.0.75), `wippy/llm` 0.5.31 and `wippy/agent` 0.5.18. Deploy the Host that loads checked details before enabling `details_viewer_check`. Web Host 1.0.74 and older show permitted live tool content as unavailable until a history read when the check is on. A Host with an older Session keeps provider thinking off when `session_show_thinking` is missing.

For the Release 2 upgrade, lock `wippy/llm` 0.5.31, `wippy/agent` 0.5.18 and Session 0.9.0, and move the app to the facade release that serves Web Host 1.0.75. Session and Host can move in either order. Web Host 1.0.75 with Session 0.8.x shows no provider thinking. Web Host 1.0.74 with Session 0.9.0 ignores the thinking chunks and fields. Turn on `session_show_thinking` and `details_viewer_check` last, after Web Host 1.0.75 serves the app.

Session 0.9.0 no longer reads `SESSION_SHOW_TOOL_DETAILS`. An app that set this environment variable must set the package parameter `session_show_tool_details` instead. Session 0.8.x also reads the parameter, so the app can switch before upgrading.

For the Release 2 rollback, first turn the settings off with `session_show_thinking: none` and `details_viewer_check: false`. Then move the facade back to the release that serves Web Host 1.0.74, and move any `@wippy-fe/*` dependencies back to `^0.0.74` with a clean front-end rebuild. Then lock Session 0.8.2, `wippy/agent` 0.5.17 and `wippy/llm` 0.5.30 with their lock hashes.

The following deployment and rollback sequence applies to Release 1.

Deploy Web Host 1.0.74 first, Session 0.8.0 second and Agent 0.5.17 last. Apps that display stored call values outside chat must set `session_show_tool_details: full` to retain permitted values. Private tools and sensitive fields remain hidden.

For rollback, pin Agent to 0.5.16 first, then Session to 0.7.4, then rebuild consumers. Session 0.7.4 ignores stored detail stamps. The rollback removes the leak fixes, private tool rules and `all_strict` refusal. It also removes Release 1 display guarantees. Treat rollback as a security downgrade.

## Tool approval

Tool approval asks the user before a tool call runs. The user approves the
call, approves all calls of a kind, or denies it. A session where approval is
on is a protected session.

Native tool approval was introduced in `wippy/session` 0.7.3. Release 1 rules
need Session 0.8.0 and, with approval active, Agent 0.5.17. Older Sessions do not
implement the Release 1 rules. The messages between the Session and a chat client are in
the [tool approval protocol](https://github.com/wippyai/session/blob/master/docs/tool-approval-protocol.md).

### Turn it on

Add the `wippy.session.traits:tool_approval` trait to an agent. Every option is
optional:

```yaml
traits:
  - id: wippy.session.traits:tool_approval
    context:
      require: marked
      approve_all: "off"
      timeout_seconds: 900
      max_requests_per_turn: 10
```

| Option | Default | Values |
|--------|---------|--------|
| `require` | `marked` | `marked`, `all`, `all_strict` |
| `approve_all` | `off` | `off`, `batch`, `tool`, `session` |
| `timeout_seconds` | 900 | 30 to 3600 |
| `max_requests_per_turn` | 10 | 1 to 50 |

- With `require: marked`, marked public tools need native approval.
  Private tools that need native approval are blocked. `tool_asks_user` tools
  use their own UI. See [Tool Metadata](./agents.md#tool-metadata). Delegation
  calls never ask under `marked`.
- With `require: all`, public calls and delegation need approval. Unmarked
  private tools run invisibly. `require: all_strict` forbids those private tools.
  Tools marked `approval: tool_asks_user` use their own UI in every mode.
  An eligible public call can be covered by an Approve all grant. A repeat of
  a call denied earlier in the turn settles without a card.
- With `approve_all: "off"`, Approve all is offered only for a tool whose
  author set `approval.approve_all: true`.
- `max_requests_per_turn` caps the approval requests in one turn. When one
  model step asks for more, no call of that step runs and the turn ends with a
  notice (error code `tool_approval_limit`).
- An invalid context fails the turn with `tool_approval_config_invalid` before
  any model call. An unknown key is invalid too, so a misspelt key cannot leave
  a weaker default in force.

### Stored requirements and active approval

Each step with the trait stores the agent's settings. The stored requirement
keeps the stricter level in the order `marked < all < all_strict`. Removing the
trait through a tool `_control` overlay or an agent switch turns native approval
off until the trait returns. The stricter stored requirement then applies again.
Grants do not apply while the agent lacks the trait or does not allow their scope.
Stored activation still protects artifact isolation.

### Capability flag

`GET /api/v1/sessions/capabilities` reports `tool_approval: 1` when the Session
supports tool approval. A client treats a missing key as "no tool approval" and
sends the same messages as before.

A chat client must also declare an approval surface for the session. The
declaration says that the client has a transcript that can show approval cards.
Approval needs a live surface for the session from any connection, or the
grace period after the last one went away. The Wippy
Web Host declares one while `<wippy-chat>` or `<wippy-chat-messages>` is
mounted, and so does its own chat. A `chat.js` UI can declare one too.
`<wippy-chat-input>` and `<wippy-session-selector>` declare none.

When no surface is live and none was ever declared, every call that needs
approval settles at once as not run (`approval_ui_unavailable`), and the turn
ends with a notice (error code `tool_approval_unavailable`). This is also what
happens with a client that does not support tool approval, such as an older
Host. After a declared surface goes away, the request waits for the grace
period below.

### What the user sees

The chat shows each waiting call as a card with the tool, a one-line summary of
the arguments and **Details**. The card offers only what the Session offered:

| Control | Effect |
|---------|--------|
| **Approve** | The call runs. |
| **Approve all** | Approves every pending call that the button covers. It shows its scope: `batch` (the calls of one model response), `tool` (this tool, for the rest of the session) or `session` (the eligible tools and delegation targets that **Details** lists). Scope `batch` creates no grant. Scope `tool` or `session` creates a grant, and later calls in that scope run without a card. |
| **Deny** | The call does not run, and no call of the batch runs. The turn ends. |
| **Deny with a reason** | The call does not run. The user's text (1 to 2,000 characters) goes to the model, and the turn continues. |
| **Stop** | The chat Stop button ends the waiting call as cancelled and ends the turn. |

When the session accepts messages during a turn (`while_running: steer`),
sending a message while a card waits skips the approval. The call does not run,
and the model continues with the message. Under the default `block` policy, the
Session refuses a message while the turn is running. Stop ends the turn.

A tool grant covers the tool at its deployment fingerprint. The fingerprint
covers the registry entry (kind, meta and data). A change only to code that the
entry points to does not change it. A session grant covers exactly the tools and
delegation targets that **Details** lists.

A grant lasts for the rest of the session and survives new turns and Session
restarts. It ends when the user revokes it, when the session is deleted, or when
the session gets another owner. A new, copied or forked session starts with no
grants.

A grant pauses in these cases:

- The tool changes, or its author sets `approve_all: false`. Only a new Approve
  all gives the authority back.
- An agent step does not permit the grant, for example when the model hands off
  to an agent without the trait. Only a user switch back to an agent that
  permits it restores the grant.

A revocation stops only the calls that the grant allowed in a batch that is not
yet released. It never stops calls that were already released, even ones that
have not started. Later calls ask again.

### Timeouts and grace period

A request waits for `timeout_seconds`. When the time runs out, the call does
not run and the turn ends.

The Session asks for a decision only while a client surface is live, or during
the grace period. If a
client declared a surface before and none is live now, the request stays
pending for a 120 second grace period, or until its deadline, whichever comes
first.

### What the model sees

A call that did not run gets a structured result. It holds no approval ID,
digest or grant ID.

```json
{
  "executed": false,
  "reason": "denied_by_user",
  "user_feedback": "Use the staging customer instead.",
  "instruction": "The tool did not run. Do not call it again with the same arguments. Follow the user's feedback."
}
```

| Reason | When | Turn |
|--------|------|------|
| `denied_by_user` | The user denied with a reason. | Continues |
| `stopped_by_user` | The user denied and stopped. | Ends |
| `not_run_batch_stopped` | A call of the batch was stopped, or the batch closed. | Ends |
| `expired` | The deadline passed. | Ends |
| `stopped` | The user pressed Stop. | Ends |
| `superseded_by_user_message` | The user sent a message. | Continues with the message |
| `interrupted` | The turn finished, crashed or was handed off. | Ends |
| `approval_ui_unavailable` | No live surface after the grace period, or none declared. | Ends, with a notice |
| `limit` | The per-turn cap was reached. | Ends, with a notice |
| `changed_before_run` | The tool entry or the call changed before release. | Continues |
| `revoked` | The grant that allowed the call was revoked, or the session changed owner, before release. | Continues |
| `repeated_denied_call` | Same call as one denied earlier in the turn. | Continues |
| `approval_check_failed` | The Session could not prepare a valid call for the check. | Continues |

### Restart and recovery

A pending approval does not survive a Session process restart. Recovery closes
the unfinished batch. A pending request becomes `interrupted`, and the model
sees the `interrupted` result. After a crash, an approved call of a batch that
was never released, and a call of a batch released before the crash, get the
plain text `interrupted, outcome unknown` when they were still pending at the
crash, because the Session cannot know whether the call ran. A row that already
ended keeps its result. No call runs again after a restart.

### Operator switch

The `tool_approval_enforcement` requirement of `wippy/session` (environment
variable `SESSION_TOOL_APPROVAL_ENFORCEMENT`) is `enforce` by default. The
value `off` skips the approval gate for every session and logs a warning for
each skipped check. This is a security downgrade, meant for rollback. Any other
value reads as `enforce`.

```yaml
- name: dep.wippy.session
  kind: ns.dependency
  component: wippy/session
  parameters:
    - name: tool_approval_enforcement
      value: "off"
```

The switch skips only the gate. The Session still validates the trait, so an
invalid context still fails the turn. It still stores the activation, so the
Web Host still isolates content and the `isolation_required` refusal below
still applies. Grants stay with their session and apply again when enforcement
returns.

### Artifacts in protected sessions

The Web Host cannot isolate JSON or packaged web content. In a protected
session the Session refuses a `_control.artifacts` item that holds such
content, whether new or as an update. That includes a number or a boolean, and
text that parses as a JSON number, boolean or `null`. It allows HTML, markdown, a JSON string,
a Session form tag (`wippy-form`) without `on*` props, and `view_ref` items.
One refused item refuses the whole list, and nothing is written. The tool call
fails with an error that starts with `isolation_required:`, and the model can
return HTML or markdown instead. See [Proxy & Isolation](../frontend/web-host/proxy-isolation.md#protected-sessions-and-isolated-artifacts)
for what the Host does with the content.

### Known limits

- Only tool calls of chat sessions are checked. Dataflow, Temporal, CLI loops
  and direct `funcs.call` are not.
- Tools that a delegated child agent calls are not checked.
- Approval protects against the model, tool results and other users. It does
  not protect against code that already runs as the user in the browser, such
  as an app page.
- Where the registry cannot pin a tool version, a small race remains between
  the recheck at release and the start of the call.

## Related pages

- [Agents](./agents.md) describes agent definitions and general trait behavior,
  and how a tool marks itself for approval.
- [Chat Web Components](../frontend/micro-frontends/chat-web-components.md) describes composer behavior, acknowledgements, pending messages, and reconnects.
