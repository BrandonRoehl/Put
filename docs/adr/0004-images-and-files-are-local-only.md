# Images and files are local-only

Any Register containing image or file data — image payloads, file references, copied file bytes, or attributed-string attachments — never syncs to iCloud. Text, rich-text (without embedded attachments), and link Registers sync with their Register Bins, while image and file Registers stay on the capturing Mac. This keeps large binary assets out of CloudKit and keeps copied files off Apple's servers; the trade-off is that Sync is partial by Register kind and device settings stay local.

## Consequences

- A Register moved to a synced Register Bin still syncs only if its kind/payload is sync-eligible.
- File references and missing-reference states are always device-local.
- Sync conflict prompts only cover sync-eligible data.
