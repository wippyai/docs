---
title: "Chat Web Components"
description: "Reference for embedding the host-provided chat, message list, composer, and session selector custom elements."
---

# Chat Web Components

**Classification: API reference with partial embedding examples.** The HTML
and JavaScript blocks assume a hosted child where the chat element shell is
available, a valid session UUID or agent start token, and application-owned
mount and teardown code.

The Wippy chat UI is available as **composable custom elements** in contexts
where the Host injects the chat shell. A srcdoc iframe child can embed live
chat by tag without Vue imports or registration. The elements use the same chat
components and `ChatTransport` → `SessionManager` data layer as the host.

These are host-provided elements to consume. Unlike a
[Web Component](./web-component.md) that you build yourself, you do not author
or register them. The srcdoc iframe injector makes them available by tag. The
Web Fragment gateway in the pinned Framework release deliberately omits
`chat.js`, so a Fragment page cannot assume these tags exist; use the host chat
controls there instead (see [How they load](#how-they-load)).

> Use these when you want a chat surface *inside your own page or panel*. To open the host's own chat panel imperatively instead, use `host.startChat(token)` / `host.openSession(sessionUUID)` from `@wippy-fe/proxy` (see [Proxy API](./proxy-api.md)).

## The elements

| Tag | Renders | Key attributes | Events |
|-----|---------|----------------|--------|
| `<wippy-chat>` | Full chat — header + messages + input | `session-id`, `start-token`, `agent`, `show-selector`, `hide-header` | `session-started`, `error` |
| `<wippy-chat-messages>` | Message list only | `session-id` | — |
| `<wippy-chat-input>` | Composer only | `session-id` | — |
| `<wippy-session-selector>` | Session picker | `active-session-id` | `select` |

Every element also accepts two per-instance theming attributes — **`custom-css`** and **`css-variables`** — covered in [Theming](#theming).

## How they load

The chat elements ship like
[`<wippy-loading>`](../web-host/packages.md#wippy-feloading): a small
`@wippy-fe/chat.js` shell auto-registers all four tags. The srcdoc iframe
injector includes it in the host `scripts` array alongside `loading.js` and
`proxy.js`, so iframe-delivered pages do not install a package or call
`customElements.define()`.

The Framework's Web Fragment gateway injects `loading.js` and
`proxy-fragment.js`, but not `chat.js`. Fragment-delivered pages should use
`host.startChat()` or `host.openSession()` unless a later platform contract
adds an explicit chat-shell opt-in. Direct web components mounted in the host
document must likewise not assume that another child realm registered the tags.

The implementation dependencies are code-split into a separate `chat-internals.[hash].js` chunk and **lazy-loaded on first mount**. While the chunk downloads, the element shows a `<wippy-loading>` placeholder; if the load fails it shows `<wippy-error>`. Pages that never mount a chat tag do not load the internals.

## `<wippy-chat>`

Reactive session control requires Web Host `1.0.51` or newer. The element shell
is a Host-injected asset rather than a public `@wippy-fe/chat` package; older
Host releases only support the initial mount reliably.

The full chat surface: header, scrollable message list, and composer.

| Attribute | Type | Default | Description |
|-----------|------|---------|-------------|
| `session-id` | string | — | Render this existing session (a session UUID). |
| `start-token` | string | — | Agent start token; starts a **new** session on mount when no `session-id` is set. |
| `agent` | string | — | Agent name (or title) to pre-select in the empty state, shown when no session is open. |
| `show-selector` | boolean | inherited | Inherited visibility is the inverse of hideSessionSelector. Default false without config. |
| `allow-select-model` | boolean | inherited, then true | Override model selection for this instance. |
| `hide-header` | boolean | `false` | Hide the agent/model header bar (for compact embeds). |
| `tool-approval-display` | string | AppConfig `toolApproval.display`, then `compact` | How tool approval cards start: `compact` or `expanded`. See [Tool approval cards](#tool-approval-cards). |

**Events** (dispatched as `CustomEvent`s on the element; read `event.detail`):

| Event | `detail` | When |
|-------|----------|------|
| `session-started` | `{ sessionId: string }` | A session is started — from `start-token` on mount, or by user action. |
| `error` | `{ message: string }` | Session initialization fails (e.g. an invalid `start-token`). |

```html
<!-- Start a new session from an agent start token -->
<wippy-chat start-token="agent-start-token" agent="researcher"></wippy-chat>

<!-- Pin an existing session -->
<wippy-chat session-id="019eb2ae-1234-5678-abcd-ef1234567890"></wippy-chat>

<!-- Built-in selector, no header bar -->
<wippy-chat show-selector hide-header></wippy-chat>
```

```javascript
document.querySelector('wippy-chat')
  .addEventListener('session-started', (e) => {
    console.log('session:', e.detail.sessionId)
  })
```

### Reactive control without remounting

Keep one `<wippy-chat>` element mounted and update its attributes. A changed
`session-id` opens that session in place. Setting `session-id=""` or removing a
previously controlled attribute is an explicit **New Chat** transition: it
clears both the pinned and shared active session. An element that never had a
`session-id` remains selector-driven instead; absence on first mount is not a
clear command.

When a `start-token` is present, clearing `session-id` starts from that token
again. Changing the token also starts in place. The element consumes a token
once per custom-element host, so reconnecting or moving the same element does
not replay a live start. If a newer token, controlled session, manual selection,
or disconnect supersedes an in-flight start, the stale result cannot replace
the current session; any late-created session is closed.

```javascript
const chat = document.querySelector('wippy-chat')

chat.setAttribute('session-id', existingSessionId)

// New Chat with an agent. No element replacement is required.
chat.setAttribute('start-token', agentStartToken)
chat.removeAttribute('session-id')
```

Managed-layout component resolvers update and remove props on the existing
custom element. They remount only when `tagName` changes, preserving the chat
input, scroll position, and element-owned lifecycle state across panel updates.

## `<wippy-chat-messages>` and `<wippy-chat-input>`

The message list and the composer as separate elements, so you can lay them out yourself. Each takes a single `session-id`; with no explicit `session-id` they follow the [shared active session](#composition-and-shared-session) set by a `<wippy-session-selector>`. Neither emits events.

```html
<!-- Custom layout: messages above, composer below -->
<div style="display:flex; flex-direction:column; height:100%;">
  <wippy-chat-messages session-id="019eb2ae-…"></wippy-chat-messages>
  <wippy-chat-input    session-id="019eb2ae-…"></wippy-chat-input>
</div>
```

## `<wippy-session-selector>`

A session picker. It drives the shared active session that other elements follow.

| Attribute | Type | Default | Description |
|-----------|------|---------|-------------|
| `active-session-id` | string | — | Highlight this session as active. |

**Event:**

| Event | `detail` | When |
|-------|----------|------|
| `select` | `{ sessionId: string }` | The user picks a session. The picked session becomes the shared active session. |

```html
<wippy-session-selector></wippy-session-selector>
```

```javascript
document.querySelector('wippy-session-selector')
  .addEventListener('select', (e) => {
    console.log('picked:', e.detail.sessionId)
  })
```

## Composition and shared session

Elements with **no explicit `session-id`** follow the `<wippy-session-selector>`'s pick via the manager's shared `activeSessionId`. So a selector plus a chat (or a selector plus a separate messages + input) on one page stay in sync — pick a session in the selector and the others update. Elements that **do** carry an explicit `session-id` (or `start-token`) are pinned and ignore the selector.

```html
<!-- Selector + chat: the chat follows the picked session -->
<wippy-session-selector></wippy-session-selector>
<wippy-chat></wippy-chat>

<!-- Selector + split message list / composer, all following the selector -->
<wippy-session-selector></wippy-session-selector>
<wippy-chat-messages></wippy-chat-messages>
<wippy-chat-input></wippy-chat-input>

<!-- Pinned chat alongside a selector-driven one -->
<wippy-chat session-id="019eb2ae-…"></wippy-chat>  <!-- ignores the selector -->
<wippy-chat></wippy-chat>                            <!-- follows the selector -->
```

## Live steering and delivery state

Available with Web Host 1.0.59 and `wippy/session` 0.6.3. The built-in chat,
`<wippy-chat>`, and the separate input and message elements share the same
handlers. Enable steering on the session or agent; no frontend flag is needed.
See [Sessions](../../framework/sessions.md) for the traits, policy tool, and
Stop lifecycle.

The composer follows the session's public `interaction` state when the server
provides it:

```ts
interaction?: {
  can_send: boolean
  revision: number
}
```

When `can_send` is true during generation, the composer shows Send beside
Stop. Stop still follows the session status. A newer revision replaces the
current interaction state, including an explicit `false`. Older revisions are
ignored. A malformed interaction update leaves the last valid state in place.
A full REST response with no `interaction` clears the cached value and restores
the legacy status-based behavior. A partial WebSocket update that omits it does
not clear the current value.

### Outgoing messages in Web Host 1.0.75

When you send a message in `<wippy-chat>`, the composer moves the text and
completed file references to a local **Sending** row and clears the input.
You can start another draft while the first send is in flight. An empty
input does not confirm delivery.

After persistence, Session returns a `received` event with the original
`request_id` and a server-assigned `message_id`. A matching receipt reconciles
the outgoing row. A receipt for another request updates history independently.
Neither should overwrite a newer draft. The acknowledgement and broadcast
merge into one history row by server message ID.

- **Undelivered** can indicate a request-matched rejection. Check the error
  before correcting the message.
- **Delivery not confirmed** means the server may have accepted the message.
  The outgoing row retains the submitted content. A late matching receipt can
  still resolve it. If the receipt was lost, a refresh can show both the
  local row and the saved message. Seeing the same text twice does not prove
  that the server saved two messages. Check history before resending, since
  repeating a typed send can create a duplicate.

Steering messages are displayed as pending until the session applies them to a
model prompt. The existing message topic carries a `type: "update"` patch with
the changed `input` metadata. Applied state always wins if events arrive out of
order. Pending messages outside the current history page are merged by their server message
ID. Reload and WebSocket reconnect refresh the selected session and history.
If that refresh fails, the current visible state is preserved.

Stop is confirmed by a session `update` carrying its request ID after the stop
state is committed. Rejected commands return an `error` event with the same
request ID. The built-in chat and the chat web components share these handlers.

## Tool call rows

Web Host 1.0.71 uses the same tool call row for live events and stored history
in built-in chat and the chat web components. With `wippy/session` 0.6.5 or
later, each tool event carries the stored row ID as `message_id`. Chat uses that
ID to update the row after a refresh or reconnect.

Session versions 0.2.0 through 0.6.4 send the provider call ID. Chat matches it
to a running row for the same tool within the active turn. The next history read
assigns the stored ID. A completed live result stays visible if history still
reports it as pending. When the turn ends or the socket disconnects, open rows
stop matching later calls. Chat refreshes any rows that were still running so
they can show the stored result, including cancellation after Stop.

A Session notice, such as the notice after Stop, stays visible through history
reads. It can still repeat while a message waits for admission or when the client
and server clocks differ.

With an older Session, a delayed start event can briefly show a second row if
history has already returned the completed call. The next history read
reconciles the rows.

## Theming

Each element renders in a shadow root, so host page styles do not leak in or out. Two mechanisms apply theme:

- **Inherited CSS variables.** Theme custom properties (`--p-primary-*`, `--p-text-color`, …) inherit across the shadow boundary from the host theme, so the chat follows the active palette and dark/light mode. Selector-based styles (PrimeVue, markdown, Tailwind) are bundled into a `chat-elements.css` sheet and injected into the shadow root. `PrimeVuePlugin` redirects the default body/null Portal target to a pinned overlay layer inside the owning shadow root. Do not set `appendTo: 'self'` routinely: that is an explicit inline-placement opt-in and can clip inside scrolling Dialog or Drawer content. Toasts are delegated to the **host's native toast** over the proxy rather than rendered in-shadow.
- **Per-instance overrides.** Every element accepts two attributes:

| Attribute | Type | Effect |
|-----------|------|--------|
| `custom-css` | string | Raw CSS appended **last** into the element's shadow root, so it wins by order. |
| `css-variables` | object (JSON) | Per-instance CSS variable overrides applied to `:host`. Keys may omit the leading `--`. |

Treat both attributes as trusted application configuration. Do not copy
untrusted user input into raw CSS or variable values; CSS can alter or obscure
the embedded interface and can initiate external resource requests.

```html
<wippy-chat
  session-id="019eb2ae-…"
  custom-css=".message-item { max-width: 80%; }"
></wippy-chat>
```

Omitting `css-variables` is the normal facade-respecting path. Per-instance color overrides are for deliberate embedding isolation, not routine restyling.

For the full theming model — semantic variables, dark/light flipping, and how the host injects shadow-DOM CSS — see [Theming: Web Components](./web-component-theming.md).

### Cancelled tool calls

In Web Host 1.0.66, the built-in chat and the chat elements show a tool call
that the Session cancelled as cancelled, with the Stop icon. They do not show
it as an error. This applies when Stop, a failed turn, an agent handoff, or a
command bus failure cancels the call, and also after a reload. Two classes mark
the cancelled state:

| Class | Element |
|-------|---------|
| `chat-message--cancelled` | The content of a single tool row |
| `chat-tool-group__badge--cancelled` | A badge in a group of tool rows |

The default style is a muted left border. A theme that restyles
`chat-message--success`, `chat-message--error`, or
`chat-tool-group__badge--success` for tool rows may need rules for the new
classes as well.

The Host reads `outcome: "cancelled"` on the `function_error` event, and
`status: "error"` with `outcome: "cancelled"` on the stored `function` row.
The live state needs a Session that sends `outcome` on the event, which is
`wippy/session` 0.6.9 or newer. Session 0.6.8 sends `status: "cancelled"` on
the event instead, and the Host does not read it.

## Tool approval cards

With a Session that declares `tool_approval: 1` in
`GET /api/v1/sessions/capabilities`, an agent can require the user to approve a
tool call before it runs. Tool approval cards need Web Host 1.0.72 or newer.
With an older Host, a call that
needs approval does not run (`approval_ui_unavailable`), and the turn ends with
a notice.

Every transcript the Host renders shows a waiting call as a card: the full
Host, `chat-iframe.html`, `<wippy-chat>` and `<wippy-chat-messages>`. A
transcript keeps the approval surface of its session declared while it is
mounted. The Session asks for a decision only while a surface is live, or during the
grace period. A live
surface for the session from any connection is enough: `<wippy-chat>`,
`<wippy-chat-messages>`, the Host's own chat, or a `chat.js` UI that declares
one. `<wippy-chat-input>` and `<wippy-session-selector>` declare none. When no
surface is live and none was ever declared, calls that need approval settle at
once as not run. After a declared surface goes away, the request waits for a
120 second grace period or its deadline.

The `tool-approval-display` attribute of `<wippy-chat>` sets how cards start:

| Value | Card |
|-------|------|
| `compact` | Two lines: the summary with **Details**, then the buttons. This is the default. |
| `expanded` | The card starts with **Details** open. |

The attribute overrides the AppConfig `toolApproval.display` for this chat. A
missing or invalid value uses the AppConfig value, and then `compact`.

```html
<wippy-chat session-id="019eb2ae-1234-5678-abcd-ef1234567890"
            tool-approval-display="expanded"></wippy-chat>
```

What the card does:

- **Buttons.** **Approve** (`1`), **Approve all** (`2`, only when the Session
  offers it, with its scope label), **Deny** (`3`), and a pen button that
  opens a reason field (`Shift+3`) to deny with feedback. The card offers only
  what the Session offered.
- **Committed state only.** The card shows a decided state only from committed
  data. A refusal shows the server message with **Retry**. After 30 seconds
  without a reply the card says "Decision not confirmed". While the socket is
  down the buttons are disabled.
- **Trusted input only.** A decision leaves the Host only for a real click or
  key press. A script cannot decide through `click()` or a synthetic event.
  A card ignores activation for 500 ms after it appears or moves. The keys work
  only while focus is inside the card, and never in an input or during IME
  composition.
- **Composer.** While the session waits, a status line says "Approval needed"
  with **Review**, and `Alt+Shift+A` does the same. Typing stays enabled.
  When the session accepts messages during a turn (`while_running: steer`),
  sending a message skips the approval, and the call does not run. Under the
  default `block` policy, sending is refused while the turn is running. Stop ends
  the turn.
- **Grants.** A chip lists the Approve all grants of the session. **Revoke**
  removes one.
- **Decided calls.** A decided call becomes a compact row, for example
  "Approved, 12:04" or "Denied". A call that a grant allowed keeps its tool chip
  with an "Auto-approved" mark. A call that did not run shows "Not run" with the
  reason.

The Host's relays refuse `tool_approval`, `tool_approval_grant_revoke` and
`tool_approval_surface` from child pages and components, and they remove
approval data from the events they relay. These guards cover only the Host's
relays. Code that holds the user's token, such as an app page, a `<wippy-chat>`
that the app places, or a `chat.js` UI, can still decide as the user.

A custom UI built on `chat.js` takes the same duties. It checks the capability,
declares its surface with `setToolApprovalUi(sessionId, true)`, withdraws it
when its transcript unmounts, and decides with `respondToolApproval` and
`revokeToolApprovalGrant`. Without a live surface, and outside the grace period, the Session does not ask.

The cards expose `--wippy-host-approval-*` tokens, `.chat-approval*` classes and
`approval*` shadow parts. The theme package documents them in its
`THEMING.md`, under "Tool approval card".

## Release 1 tool details and Attention

Use Web Host 1.0.74 with Session 0.8.0 and, with approval active, Agent 0.5.17. Public tool rows show only the allowed detail level. Full values remain masked; private calls have no row. Pending native approval cards show masked arguments even when normal details are hidden. Tools marked `approval: tool_asks_user` use their own UI without a native card. See [Sessions](../../framework/sessions.md).

Attention is on only with `attention.enabled: true`. Missing configuration, `{}` and truthy non-booleans count as off. Actions also need `attention.agentActions.enabled: true`. Capture also needs `attention.visualCapture.enabled: true`. Hosts 1.0.72 and 1.0.73 lose Attention and do not show the new informational notice. Host 1.0.74 supplies the availability declaration and enforces the child relay boundary.

The Session filters unavailable tool groups and stores one informational notice per availability change. A hidden chat keeps an already waiting UI action and its deadline, and shows the same action when reopened. New turns from a hidden chat have no UI actions or capture. Configuration losses and disconnects settle affected pending calls as unavailable. Automatic attachment controls do not disable read tools.

## Release 2 provider thinking

Web Host 1.0.75 with Session 0.9.0 shows one thinking box per model step, in order with tool rows. The npm packages are 0.0.75, including the new `@wippy-fe/thinking`. Each box uses its row's level and availability. Live text needs level `full` and the Session capability `thinking_stream`. A provider summary remains a summary at `full`.

Importing `@wippy-fe/thinking` registers `<wippy-thinking>`. The element has no runtime dependencies. The caller supplies `level`, `availability`, `kind`, `state`, text and timing from the permitted Session data. The element renders text without HTML or Markdown. It makes no network requests and stores no content in browser storage.

The header starts collapsed. Permitted text supports scrolling, Copy and Open in dialog. Display options use the element's own attribute first, then the nearest parent with that attribute, across shadow roots. Boolean options accept `true` and `false`; missing or unknown values use true.

| Attribute | Effect |
|---|---|
| `data-thinking-permission` | Can only lower the row level to `none`, `summary` or `full`. Unknown means `none`; missing keeps the row level. |
| `data-thinking-show-loader` | Show the loader. |
| `data-thinking-show-label` | Show the visible label; the accessible name remains. |
| `data-thinking-show-timer` | Show duration. |
| `data-thinking-show-preview` | Show the latest sentence while running and closed. |
| `data-thinking-auto-collapse` | Collapse when the answer starts unless the reader opened the view. |
| `data-details-show-hidden-note` | Show the reasoning-hidden note. |

With `details_viewer_check`, live events contain descriptors only. Opening a tool row or thinking box loads REST history with the authenticated reader's check. For standalone use, `needs-check` and `load-state` let the caller handle `wippy-thinking-load`, supply checked text and offer retry after failure. The element cannot raise a row's permission or availability.

Style the element with `--wippy-host-thinking-*` and shared details custom properties, `.wippy-thinking` classes, state attributes and shadow parts. Standalone parts include `text` and `copy`; Host parts use `thinking-text` and `thinking-copy`. The package README at [`npm/@wippy-fe--thinking/README.md`](https://www.npmjs.com/package/@wippy-fe/thinking) defines the complete input, display and styling API.

Thinking stays separate from message copy, exports, edited messages, prompts and Attention capture. See [Session thinking and the viewer check](../../framework/sessions.md).

## Runtime wiring

Inside a srcdoc iframe child, the elements require no additional setup. Auth
and config come from the injected proxy runtime; REST and WebSocket use the
config's environment URLs. When a chat tag mounts, the already-registered
shell loads the internals on demand and connects with the child's existing
session. Web Fragment and direct-host contexts have the availability limits
described in [How they load](#how-they-load).

## See Also

- [Web Component (`view.component`)](./web-component.md) — building your own custom element
- [@wippy-fe Packages](../web-host/packages.md) — the host import map and injected element shells (`@wippy-fe/chat`, `@wippy-fe/loading`)
- [Theming: Web Components](./web-component-theming.md) — shadow-DOM CSS and semantic variables
- [Proxy API](./proxy-api.md) — `host.startChat` / `host.openSession` and the rest of `@wippy-fe/proxy`
- [Proxy & Isolation](../web-host/proxy-isolation.md) — how the host injects scripts and config into children

## UI policy in 1.0.62

Web Host 1.0.62 shares the following chat policy with child applications. `hostConfig` belongs to the Web Host wrapper and is never included in child payloads. A managed layout has no built-in chat by default. Applications that live entirely in a child use top-level policy or package overrides.

[UI policy, precedence, and compatibility](../web-host/bootstrap.md#ui-policy-in-1062)
