# Settings — MCP

Put includes an opt-in local MCP server so AI coding and writing tools can query accessible Register Bins and Registers. The server is device-local, off by default, and never listens beyond loopback.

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
- **Tools & Privacy** caption lists the tools and states that the server is local only while Put is running, locked Register Bins are hidden, and image/file bytes are never returned.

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

All six tools use the canonical local store and the shared accessible-Register Bin
seam (`RegisterBinAccessProviding`). In production that seam is backed by
`LockedRegisterBinAccessProvider`, which reads device-local lock state. Locked or
otherwise inaccessible Register Bins and their Registers are excluded; MCP has no
overlay unlock session and never reads lock storage directly. Reads never return
image or file bytes or embedded attachments. `create_register_bin` is unaffected by
existing locks and creates an accessible, unlocked Register Bin.

Tool validation and domain failures return MCP tool errors (`isError: true` with a concise message and no structured content). Missing or malformed argument types/UUIDs/palette names return JSON-RPC invalid params (`-32602`), matching the transport rules above.

### `list_register_bins`

Input: `{}` (no arguments).

Returns `{ "registerBins": [ ... ] }` in Register Bin order:
- `id`: UUID string
- `name`: string
- `color`: palette name (`red|orange|yellow|green|blue|purple|pink|gray`)
- `is_clipboard_history`: boolean
- `register_count`: integer number of Registers in that Register Bin

### `search_registers`

Inputs (all optional, `additionalProperties: false`):
- `query`: string, default empty. Uses Put's case- and diacritic-insensitive `localizedStandardContains` search over the persisted derived searchable text (text/rich plain text, URLs, file names, Source app name; no OCR).
- `register_bin_id`: UUID string of an accessible Register Bin. Inaccessible/unknown ids return the tool error `Bin not found`.
- `kind`: `text|richText|link|image|files`.
- `limit`: integer, default `20`, valid `1–100`; out-of-range or non-integer values return invalid params.

Returns `{ "registers": [ ... ] }` ordered newest-entered across accessible Register Bins, with deterministic tie-break by `id.uuidString` ascending. Each summary contains:
- `id`, `kind`
- `text_preview`: plain text projection truncated to at most 500 characters
- `text_truncated`: boolean
- `character_count`: full projection character count
- `source_app`: `{ "bundle_id": string|null, "name": string|null }`
- `registerBin`: Register Bin summary object
- `capture_time`, `entry_time`: ISO-8601 timestamps or `null`

Image and file bytes are never returned; image summaries have an empty text preview and zero character count. File summaries expose names/text projections only.

### `get_register`

Input (`additionalProperties: false`):
- `id` (required): UUID string of an accessible Register. Invalid UUIDs return invalid params; missing, locked, or otherwise inaccessible Registers all return the same `Register not found` tool error without revealing whether the Register exists.

Returns one Register's full detail:
- `id`, `kind`
- `text`: full plain-text projection, never truncated
- `urls`: array of non-file URL strings
- `file_names`: array of file display names
- `source_app`: `{ "bundle_id": string|null, "name": string|null }`
- `registerBin`: Register Bin summary object
- `capture_time`, `entry_time`: ISO-8601 timestamps or `null`
- `is_local_only`: boolean; true for Registers carrying image/file data or embedded attachments
- `has_image_data`, `has_file_data`: booleans describing whether the Register carries those local-only payloads

Image and file bytes and embedded attachment payloads are never serialized; only text, URLs, file names, and metadata are returned.

### `list_recent_registers`

Inputs (all optional, `additionalProperties: false`):
- `register_bin_id`: UUID string of an accessible Register Bin. Inaccessible/unknown ids return the tool error `Bin not found`.
- `kind`: `text|richText|link|image|files`.
- `limit`: integer, default `20`, valid `1–100`; out-of-range or non-integer values return invalid params.

Returns `{ "registers": [ ... ] }` of accessible Register summaries newest-entered first with the same deterministic `id.uuidString` ascending tie-break as `search_registers`, excluding inaccessible Register Bins. Summaries use the same contract as `search_registers`.

### `create_register_bin`

Inputs (`additionalProperties: false`):
- `name` (required): string. Leading/trailing whitespace is trimmed using the same normalization as the UI. A blank or whitespace-only name returns the tool error `Name cannot be blank`; missing or non-string values return invalid params.
- `color` (optional): one of `red|orange|yellow|green|blue|purple|pink|gray`; defaults to `gray`. Unknown or non-string values return invalid params.

Creates the Register Bin through the canonical store with the same name normalization, ordering (appended after existing custom Register Bins), and timestamp behavior as the UI. Duplicate names are allowed; the new Register Bin is unlocked and has zero Registers. This tool is unaffected by existing locked Register Bins.

Returns the Register Bin summary directly:
`{ "id", "name", "color", "is_clipboard_history", "register_count" }`.

On success it invokes the same overlay reload and Sync projection refresh callbacks as UI mutations, exactly once. Validation or storage failure returns a tool error, leaves canonical state unchanged, and triggers no refresh.

### `move_register`

Inputs (`additionalProperties: false`):
- `register_id` (required): UUID string of an accessible Register.
- `register_bin_id` (required): UUID string of an accessible destination Register Bin.

Both ids are required; missing, non-string, or malformed UUID values return invalid params. Both source and destination are validated through the shared accessible-Register Bin seam (never by reading lock storage directly):

- A missing or locked source Register returns the tool error `Register not found`.
- A missing or locked destination Register Bin returns the tool error `Bin not found`.

Both errors use the same wording for missing and locked ids so locked existence is not leaked. Moving into or out of a locked Register Bin never mutates state.

Moves through the canonical single-Register move operation: the Register is removed from its source, enters the front of the destination with a fresh entry time, keeps its original capture time, and updates canonical metadata and searchable projections. Moving into Clipboard History applies history-capacity eviction (oldest-entered first); custom Register Bins are uncapped.

If the Register is already in the destination, the move is idempotent: canonical state is unchanged, the existing summary is returned, and one success refresh still runs.

Returns the updated Register summary directly with the same shape as `search_registers` summaries, including the destination Register Bin summary with its post-move `register_count`.

On success it invokes the overlay reload and Sync projection refresh callbacks once. Validation or storage failure returns a tool error (storage failures return `Storage failure`), canonical state rolls back coherently, and no refresh runs.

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
- `PutMCPToolService` uses the canonical `PutStore`, the shared `RegisterBinAccessProviding` accessible-Register Bin seam, and existing post-mutation refresh callbacks (overlay reload and Sync refresh) for all six tools. Write tools call the canonical Register Bin creation and Register move operations and invoke refresh callbacks only after a successful mutation. Tests inject a deterministic clock for timestamps. `PutAppServices.access`, `PutIntentService`, and `MCPSettingsModel` default to `LockedRegisterBinAccessProvider`, so production lock state is enforced without MCP reading lock storage directly.
- `MCPHTTPRequestProcessor` owns bearer authorization and HTTP routing.
- `MCPSettingsModel` owns persisted enable/port/token state, status, listener lifecycle, and cancellation of stale starts. Tests inject a fake `MCPListening` listener.
- `MCPLoopbackListener` is the Network.framework listener bound exclusively to IPv4 loopback.

## Verification and manual real-client check

Automated tests cover JSON-RPC framing, auth, settings persistence, port validation/rollback, fake-listener lifecycle and stale-start cancellation, real in-memory canonical store tools, shared accessible-only filtering with fake and real lock state across every tool (including restore when unlocked and production wiring), schema shape, entitlements, a real ephemeral-port loopback request/response smoke test, read-tool detail/binary redaction/locked not-found equivalence, and write-tool creation, validation, idempotence, capacity eviction, storage-failure rollback, locked source/target rejection, and refresh callback counts.

Manual check with a real MCP client (for example MCP Inspector, Claude, or Codex):

1. Build and launch Put, open Settings → MCP, enable the server, and copy the endpoint and bearer token.
2. Configure the client with the sample configuration (Streamable HTTP `POST /mcp` plus `Authorization: Bearer <token>`). Confirm `initialize` and `tools/list` succeed and show `list_register_bins`, `search_registers`, `get_register`, `list_recent_registers`, `create_register_bin`, and `move_register`.
3. Call `list_register_bins`; verify accessible Register Bins appear in tab order with counts. Call `search_registers` with a copied phrase, a Register Bin id filter, a kind filter, and limits `1` and `100`; verify summaries, ordering, preview truncation, and that image/file responses contain no binary data.
4. Call `get_register` on a text, link, file, and image Register; verify full text/URLs/file names/timestamps and local-only flags are returned with no binary payloads. Call it with a missing UUID and a Register in a locked Register Bin; verify both return the identical `Register not found` tool error. Call `list_recent_registers` with Register Bin, kind, and limit filters; verify newest-entered ordering and excluded locked Register Bins.
5. Call `create_register_bin` with a padded name and omitted color, then with an explicit palette color. Verify trimmed names, gray default, palette color, appended order, zero register count, and that the overlay and Sync projection reflect the new Register Bins. Call it with a blank name and confirm `isError: true` with `Name cannot be blank` and no new Register Bin.
6. Call `move_register` to move a Register into a custom Register Bin; confirm it appears at the front with refreshed entry time, unchanged capture time, and updated summary count, and that the overlay reloads and Sync refreshes. Repeat the same move and confirm it is idempotent. Move a Register into Clipboard History with capacity at its limit and confirm oldest-entered eviction. Call it with missing/locked ids and confirm concise tool errors with no state or refresh change.
7. Disable the server in Settings and confirm client requests fail with connection refused.
8. Re-enable, click **Regenerate Token**, and confirm the old token receives `401` while the new token succeeds.
9. Lock a Register Bin and confirm it and its Registers are absent from `list_register_bins`, `search_registers`, `get_register`, and `list_recent_registers`, and rejected as `move_register` source/target; confirm `create_register_bin` still works. Unlock it and confirm the tools include it again.
10. Verify all three schemes (`Put`, `Put Copy-Only`, `Put MAS`) build and the test suite passes. Launch the MAS build locally and confirm loopback requests work with the sandbox network-server entitlement.
