# Registers are full pasteboard snapshots

A Register captures the entire pasteboard state of one copy event: every pasteboard item and all of its representations, not just one item. Copying seven files at once produces one Register, and restoring or pasting that Register writes back the exact seven-file state. This was chosen over one Register per pasteboard item so that Put can faithfully restore multi-item copies.

## Consequences

- A Register can contain multiple items and mixed representations; its card represents the whole snapshot.
- Plain-text commits project the snapshot down to text representations.
- Images/files embedded in a snapshot (including inline attributed-string attachments) are subject to the local-only storage rules.
- Capture is all-or-nothing: a changed pasteboard is retried, and a failed representation read skips the Register rather than silently losing fidelity.
- The 100,000,000-byte cap covers every byte Put persists, including opaque/custom representations; referenced files' target contents remain uncapped.
