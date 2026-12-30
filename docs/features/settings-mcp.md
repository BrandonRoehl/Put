# Settings — MCP

Put includes an opt-in local MCP server so AI coding and writing tools can query accessible Putboards and Registers. The server is device-local, off by default, and never listens beyond loopback.

## UI

Settings has a fifth **MCP** tab (`network` symbol):

- **Enable MCP server** checkbox, default OFF. Enabling persists device-locally and starts the listener.
- **Status** row:
  - `Off`
  - `Running at http://127.0.0.1:<port>/mcp`
  - `Port unavailable` (binding failed because the port is busy or not permitted)
  - `Server failed` (listener failed for another reason)
- **Port** field/stepper, default `38917`, valid range `1024–65535`. Applying a new port while running restarts the listener. If binding the new port fails, Put restores and restarts the previous port and shows the error; the persisted port stays the previous valid one. Invalid input leaves the previous port unchanged.
- **Endpoint** and **Bearer token** rows with copy buttons. The token is generated on first enable from 32 cryptographically secure random bytes encoded as 64 hex characters, stored device-locally, and never placed in the CloudKit projection.
- **Regenerate Token** replaces the token immediately and persists it; existing clients using the old token receive `401` on their next request.
- **Sample client configuration** shows a copyable Streamable HTTP configuration with the endpoint and `Authorization: Bearer <token>` header.
- **Tools & Privacy** caption lists the tools and states that the server is local only while Put is running, locked Putboards are hidden, and image/file bytes are never returned.

MCP settings (`mcp.enabled`, `mcp.port`, `mcp.token`) persist through the device-local settings store; they never sync.

## Server lifecycle and security

- The listener starts only when explicitly enabled, including at launch when previously enabled; it never starts for an OFF preference.
- Disabling stops the listener immediately and leaves the persisted preference OFF. Application termination stops the listener without changing the enabled preference.
- The listener binds only `127.0.0.1` (IPv4 loopback). There is no remote access, TLS, OAuth, or cloud relay.
- Every request, including `GET` and unknown paths, requires `Authorization: Bearer <token>` with constant-time token comparison. Missing or wrong tokens return HTTP `401` and never invoke tools.
- Requests do not log tokens or Register content.
- Responses are non-streaming `application/json`. `GET /mcp` with valid auth returns `405` (no SSE stream is supported). Unknown paths return `404` after auth.
- The Mac App Store sandboxed build includes `com.apple.security.network.server` (alongside `com.apple.security.network.client`) so loopback listening works.

## MCP transport and protocol

- Endpoint: `POST http://127.0.0.1:<port>/mcp`.
- JSON-RPC 2.0 methods:
  - `initialize`: returns server info (`name: "put"`, app version), `tools` capability, and protocol version negotiation. Supported versions are echoed; unknown versions negotiate to the latest supported (`2025-11-25`).
  - `notifications/initialized`: accepted as a notification (`202` with empty body).
  - `ping`: returns `{}`.
  - `tools/list`: returns the tool definitions, input schemas, and output schemas.
  - `tools/call`: invokes one of the tools.
- Malformed JSON returns JSON-RPC parse error `-32700` with HTTP `400`. Invalid requests return `-32600`; unknown methods return `-32601`; invalid params return `-32602`. Notifications receive no JSON-RPC response (`202`).
- Tool calls succeed with `content` text containing the JSON payload plus `structuredContent` and `isError: false`. Domain errors return `isError: true` with a concise text message and no internal details or tokens.

## Tools

All six tools use the canonical local store and the shared accessible-Putboard
seam (`PutboardAccessProviding`). In production that seam is backed by
`LockedPutboardAccessProvider`, which reads device-local lock state. MCP has no
overlay unlock session, so every currently locked Putboard and its Registers are
excluded from lists, searches, recent lists, get, and move targets. The MCP tool
service consumes the shared seam and never reads lock storage directly.
`create_putboard` is unaffected by existing locks and creates an accessible,
unlocked Putboard.

Limits are validated rather than silently clamped, and unknown/inaccessible
Putboard filters or targets return the same "Putboard not found" tool error.
`get_register` returns the same "Register not found" tool error for missing and
inaccessible/locked Registers so existence never leaks.

### `list_putboards`

Input: `{}` (no arguments).

Returns `{ "putboards": [ ... ] }` in Putboard order, omitting locked Putboards:
- `id`: UUID string
- `name`: string
- `color`: palette name (`red|orange|yellow|green|blue|purple|pink|gray`)
- `is_clipboard_history`: boolean
- `register_count`: integer number of Registers in that Putboard

### `search_registers`

Inputs (all optional, `additionalProperties: false`):
- `query`: string, default empty. Uses Put's case- and diacritic-insensitive `localizedStandardContains` search over the persisted derived searchable text (text/rich plain text, URLs, file names, Source app name; no OCR).
- `putboard_id`: UUID string of an accessible Putboard. Inaccessible/unknown ids return the tool error `Putboard not found`.
- `kind`: `text|richText|link|image|files`.
- `limit`: integer, default `20`, valid `1–100`; out-of-range or non-integer values return invalid params.

Returns `{ "registers": [ ... ] }` ordered newest-entered across accessible Putboards, with deterministic tie-break by `id.uuidString` ascending. Each summary contains:
- `id`, `kind`
- `text_preview`: plain text projection truncated to at most 500 characters
- `text_truncated`: boolean
- `character_count`: full projection character count
- `source_app`: `{ "bundle_id": string|null, "name": string|null }`
- `putboard`: Putboard summary object
- `capture_time`, `entry_time`: ISO-8601 timestamps or `null`

Image and file bytes are never returned; image summaries have an empty text preview and zero character count. File summaries expose names/text projections only.

### `list_recent_registers`

Inputs (all optional, `additionalProperties: false`):
- `putboard_id`: UUID string of an accessible Putboard.
- `kind`: `text|richText|link|image|files`.
- `limit`: integer, default `20`, valid `1–100`.

Returns `{ "registers": [ ... ] }` with the same summary contract and
newest-entered ordering as `search_registers`, excluding locked Putboards.

### `get_register`

Input: required `id` UUID string (`additionalProperties: false`).

Returns one accessible Register object:
- `id`, `kind`
- `text`: full plain-text projection (not truncated)
- `urls`: array of non-file URL strings
- `file_names`: array of referenced file display names
- `source_app`: `{ "bundle_id": string|null, "name": string|null }`
- `putboard`: Putboard summary object
- `capture_time`, `entry_time`: ISO-8601 timestamps or `null`
- `is_local_only`, `has_image_data`, `has_file_data`: booleans

Image/file bytes, attachments, snapshot payloads, and local metadata/bookmarks are
never returned. Missing and inaccessible/locked Register ids both return
`Register not found`.

### `create_putboard`

Inputs (`additionalProperties: false`):
- `name`: required string; trimmed and must be nonblank (`Name cannot be blank` tool error; missing/non-string returns invalid params)
- `color`: optional palette enum (`red|orange|yellow|green|blue|purple|pink|gray`), default `gray`; unknown/non-string returns invalid params

Creates the Putboard through the canonical store with the same trimmed-name,
ordering, and timestamp behavior as UI creation, returns its Putboard summary
directly, and runs the shared overlay reload and iCloud Sync refresh callbacks
exactly once on success. Validation or storage failures mutate nothing and
trigger no refresh. New Putboards are unlocked regardless of existing locked
Putboards.

### `move_register`

Inputs (required, `additionalProperties: false`):
- `register_id`: UUID string of an accessible Register
- `putboard_id`: UUID string of an accessible destination Putboard

Missing, non-string, or malformed ids return invalid params. Both source and
destination validate through the shared accessible-Putboard seam: a Register
owned by a locked/inaccessible Putboard returns `Register not found`, and a
locked or missing destination returns `Putboard not found` (same wording for
missing and locked ids). Uses the canonical move operation (destination-front
entry time refresh, capture time preserved, Clipboard History capacity eviction
with the post-move count returned, idempotent when already in the destination),
returns the updated Register summary directly, and triggers the shared
overlay/sync refresh callbacks exactly once on success. Storage failure returns
`Storage failure`, rolls back, and triggers no refresh.

## Sample client configuration

```json
{
  "mcpServers": {
    "put": {
      "type": "http",
      "url": "http://127.0.0.1:38917/mcp",
      "headers": {
        "Authorization": "Bearer <token>"
      }
    }
  }
}
```

## Implementation seams

- `MCPJSONRPCHandler` handles JSON-RPC/MCP framing and tool dispatch independently of networking.
- `PutMCPToolService` uses the canonical `PutStore`, the shared `PutboardAccessProviding` accessible-Putboard seam, and existing post-mutation refresh callbacks (overlay reload and Sync refresh) for write tools. `PutAppServices.access` and `MCPSettingsModel` default to `LockedPutboardAccessProvider`, so production lock state is enforced without MCP reading lock storage directly.
- `MCPHTTPRequestProcessor` owns bearer authorization and HTTP routing.
- `MCPSettingsModel` owns persisted enable/port/token state, status, listener lifecycle, and cancellation of stale starts. Tests inject a fake `MCPListening` listener.
- `MCPLoopbackListener` is the Network.framework listener bound exclusively to IPv4 loopback.

## Verification and manual real-client check

Automated tests cover JSON-RPC framing, auth, settings persistence, port validation/rollback, fake-listener lifecycle and stale-start cancellation, real in-memory canonical store tools, shared accessible-only filtering (fake and real lock state across every tool, including restore when unlocked and production wiring), create/move validation, idempotence, capacity eviction, storage-failure rollback, refresh callback counts, schema shape, entitlements, and a real ephemeral-port loopback request/response smoke test.

Manual check with a real MCP client (for example MCP Inspector, Claude, or Codex):

1. Build and launch Put, open Settings → MCP, enable the server, and copy the endpoint and bearer token.
2. Configure the client with the sample configuration (Streamable HTTP `POST /mcp` plus `Authorization: Bearer <token>`). Confirm `initialize` and `tools/list` succeed and show all six tools.
3. Call `list_putboards`; verify accessible Putboards appear in tab order with counts. Call `search_registers` with a copied phrase, a Putboard id filter, a kind filter, and limits `1` and `100`; verify summaries, ordering, preview truncation, and that image/file responses contain no binary data. Exercise `list_recent_registers` filters/limits and `get_register` fields, confirming file/image bytes are absent.
4. Call `create_putboard` with trimmed and blank names and colors; verify the new Putboard appears in Put's overlay and `list_putboards`, and that blank input errors without creating anything. Call `move_register` into it and verify the move refreshes the overlay and Sync projection.
5. Lock a custom Putboard containing Registers in Put's overlay, then confirm it is absent from `list_putboards`, `search_registers`, `list_recent_registers`, and `get_register` (locked and missing ids both return `Register not found`), and that `move_register` rejects it as source or destination while `create_putboard` still succeeds. Unlock it in the overlay and confirm MCP tools include it again.
6. Disable the server in Settings and confirm client requests fail with connection refused.
7. Re-enable, click **Regenerate Token**, and confirm the old token receives `401` while the new token succeeds.
8. Verify all three schemes (`Put`, `Put Copy-Only`, `Put MAS`) build and the test suite passes. Launch the MAS build locally and confirm loopback requests work with the sandbox network-server entitlement.
