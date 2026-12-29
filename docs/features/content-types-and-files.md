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

## Missing references and restore

- A Register containing any missing referenced file shows the missing-reference state (icon `questionmark.text.page`) and a **Locate…** action.
- Locate… relinks one missing reference at a time; the user repeats it until every reference is healthy. Pasting remains disabled until then.
- Reference mode restores the resolved original file URLs. Store Copies mode restores URLs of Put's managed copies. Both preserve original pasteboard item order; Store Copies mode does not promise the original filesystem locations.
- Single clipboard images paste image data. Linked files are read lazily through their security-scoped bookmarks; broken references stay visible in their card.

## Size and sync

- Put persists at most **100,000,000 bytes per Register** across all representations and managed bytes (see `capture.md`). Referenced files' target contents are uncapped.
- All Registers containing image or file data — images, files, directories, file references, and rich text with embedded attachments — are **Local-only Registers**: they never sync to iCloud and do not exist on other devices, even if placed on a synced Putboard (see `settings-sync.md`).
