# Content kinds and files

## Register kinds

A **Register kind** classifies a snapshot for rendering and iconography. Classify each pasteboard item with this deterministic precedence:

1. **Files**: one or more file URLs, including directories, packages, and `.zip` archives.
2. **Link**: a non-file URL pasteboard type is present, or the entire trimmed text is one absolute URL with a scheme.
3. **Rich text**: the item carries a rich-text representation (attributed string, RTF/HTML). Put stores the attributed string, rich data, and a plain-text fallback so formatting survives a rich commit.
4. **Image**: raster image data.
5. **Text**: plain text.

Link therefore wins when an item contains both URL and rich-text representations. Mixed multi-item snapshots use the first item's kind for the card/icon, with missing-reference and file-count overrides from `iconography-and-cards.md`. Multiple file or image items use their file/image counts; other multi-item snapshots use `N items`.

## Attributed strings and plain projection

- Rich text Registers preserve the attributed string and its representations.
- Inline image/file attachments inside an attributed string stay inside that Register and make the whole Register a **Local-only Register** (never synced).
- Plain-text commits emit at most one string per pasteboard item: the POSIX path for a file URL, the absolute string for a non-file URL, or otherwise the item's plain-text fallback.
- Projected strings follow item order and are joined with newlines. If no item projects text (for example an image-only snapshot), plain commit falls back to the full snapshot.

## Files and images: storage modes

Settings → General → **Files & Images** has a "File and image storage" picker:

- **Reference files on disk** (default): file URLs are stored as security-scoped bookmarks pointing at the original files, not copied. Images that exist on disk are referenced; images that only exist as clipboard data are stored as bytes in Put's local storage.
- **Store copies in Put**: file and image bytes are copied into Put's local app storage at capture time, so Registers survive the original file moving or being deleted. Directory contents are copied recursively and count toward the persisted-byte cap.

The setting applies to future captures only; existing Registers keep however they were captured. A referenced file's target contents do not count toward the cap regardless of file size.

## Paste images as files

Settings → General → **Files & Images** also has a device-local **Paste images as files** checkbox, default **OFF**. Put reads the current value when planning each commit, so toggling it applies to the next commit without restarting and it is never synced.

When the setting is OFF, image commits are unchanged from the normal full-snapshot behavior. When it is ON and the Register kind is **image**:

- The commit keeps every original representation and item in order, and appends one `public.file-url` representation to each image item. The representation is the UTF-8 absolute file URL string of the exported image file. Non-image items in a mixed snapshot are untouched, and non-image Registers are unchanged.
- The primary image representation for an item is chosen deterministically: PNG first, then JPEG, HEIC/HEIF, TIFF, then the first image-conforming representation. The filename extension comes from that UTType's preferred filename extension, with a known fallback when the type has none. Non-image representations are never chosen.
- Exported files are written with the exact selected image bytes to a deterministic per-Register/per-item path under Put's managed image-export cache directory outside Register storage. Exporting the same unchanged Register reuses the same files, and a missing or damaged file is recreated on demand.
- Multi-item and mixed snapshots preserve item order and original representations. Plain Text Mode still projects text when a projection exists; an image-only Register with no text projection keeps its full-snapshot fallback, including the appended file URL when the setting is on.
- If exporting fails or no usable image file can be produced, the commit falls back to the unmodified snapshot instead of failing.
- Exported files are derived cache only: they never sync, are not part of Register storage, and do not count toward the 100,000,000-byte Register cap. Exports for deleted or evicted Registers are removed (and a launch sweep removes orphan exports), but a file currently referenced by the system pasteboard is kept until the pasteboard no longer references it so the receiving app can read it.

Manual check: enable **Paste images as files**, copy an image, commit it from the Register Bin overlay, and paste into a browser file-upload field and into Finder; the exported file has a valid image extension and exact image bytes. With the setting off, the same commit pastes only the original image snapshot.

## Drag images as files

Dragging an image Register card out of the Register Bin overlay exposes its exported image file through the same `ImageFileExporting` service, independent of the **Paste images as files** setting:

- The image card's drag item advertises a `public.file-url` file representation pointing at the deterministic exported file under Put's managed image-export cache. The file is produced on demand at drag time (using the same PNG/JPEG/HEIC/TIFF primary selection, filename extension, idempotent reuse, and missing-file repair as paste export), and exists when the drop occurs.
- The internal `com.brandonroehl.Put.dragPayload` Register payload is advertised alongside the file representation. Dragging the same image card onto a Register Bin tab still moves the Register through the existing Register Bin tab drop handling.
- Non-image cards keep their existing internal drag payload and do not invoke the image exporter or advertise a file URL representation. Register Bin tab drag-reordering is unchanged.
- If export fails at drag time (exporter error, no usable image, or missing file), the drag degrades without crashing: the internal Put payload remains usable and the external file representation fails cleanly. Repeated drags of the same Register reuse the deterministic file path and do not create duplicate export files.
- Multi-item image snapshots resolve their deterministic exported files in item order; the external file representation supplies the first exported item, and the drag provider exposes every exported file URL for that Register.
- Drag export is asynchronous work owned by the nonisolated drag provider and exporter, checks cancellation before and after export, and discards stale results when a drag is cancelled. Exports remain local-only derived cache: they never sync and are cleaned up with their Register.

Manual drag checks:

- Capture an image Register, open the Register Bin overlay, and drag its card to Finder (desktop or an open Finder window). A file with the deterministic name (for example `0.png`), valid image extension, and the exact image bytes appears; the original Register stays in its Register Bin.
- Drag the same image card to a browser file-upload field (for example an `<input type="file">` upload area). The browser accepts the dragged image file and can submit it.
- Drag the image card onto a Register Bin tab. The Register moves to that Register Bin as before; dragging does not leave the overlay stuck or create duplicate export files.
- Drag a text or link card to Finder and to a Register Bin tab. External file drop is unchanged (no file is offered), and the Register Bin tab drop behavior is unchanged.

## Missing references and restore

- A Register containing any missing referenced file shows the missing-reference state (icon `questionmark.text.page`) and a **Locate…** action.
- Locate… relinks one missing reference at a time; the user repeats it until every reference is healthy. Pasting remains disabled until then.
- Reference mode restores the resolved original file URLs. Store Copies mode restores URLs of Put's managed copies. Both preserve original pasteboard item order; Store Copies mode does not promise the original filesystem locations.
- Single clipboard images paste image data. Linked files are read lazily through their security-scoped bookmarks; broken references stay visible in their card.

## Size and sync

- Put persists at most **100,000,000 bytes per Register** across all representations, derived Search text, and managed bytes (see `capture.md`). Referenced files' target contents are uncapped. Legacy Registers that exceed the cap under this accounting stay intact during Search-text backfill; they are not truncated or deleted.
- All Registers containing image or file data — images, files, directories, file references, and rich text with embedded attachments — are **Local-only Registers**: they never sync to iCloud and do not exist on other devices, even if placed on a synced Register Bin (see `settings-sync.md`).
