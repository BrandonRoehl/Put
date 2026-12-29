# Content kinds and files

## Register kinds

A **Register kind** classifies a snapshot for rendering and iconography:

- **Text**: plain text.
- **Rich text**: snapshot carries a rich-text representation (attributed string, RTF/HTML). Put stores the attributed string, rich data, and a plain-text fallback so formatting survives a rich commit.
- **Link**: a URL pasteboard type is present, or the entire trimmed text is a single URL.
- **Image**: raster image data or image file copied from disk.
- **Files**: one or more file URLs (including `.zip` archives).

Mixed snapshots use the first item's kind for the card/icon (see `iconography-and-cards.md` for icon overrides).

## Attributed strings

- Rich text Registers preserve the attributed string and its representations.
- Inline image/file attachments inside an attributed string stay inside that Register and make the whole Register a **Local-only Register** (never synced).
- Plain-text commits project the snapshot down to a single plain-text pasteboard string: walk items in order taking plain text, link absolute URL strings, and POSIX paths for file URLs, joined with newlines. If nothing text-bearing exists (e.g. image-only), plain commit falls back to the full snapshot.

## Files and images: reference mode

Settings → General → **Files & Images** has a "File and image storage" picker:

- **Reference files on disk** (default): file URLs are stored as security-scoped bookmarks pointing at the original files, not copied. Images that exist on disk are referenced; images that only exist as clipboard data are stored as bytes in Put's local storage.
- **Store copies in Put**: file and image bytes are copied into Put's local app storage at capture time, so Registers survive the original file moving or being deleted.

The setting applies to future captures only; existing Registers keep however they were captured. Referenced files count as one Register regardless of file size.

## Missing references and restore

- A Register containing any missing referenced file shows the missing-reference state (icon `questionmark.text.page`) and a "Locate…" action that opens a file picker to relink the missing file(s).
- Pasting a snapshot with missing references is disabled until every reference is relinked.
- A healthy multi-file snapshot pastes the exact original file URLs in original order. Single clipboard images paste image data.
- Linked files are read lazily through their security-scoped bookmarks; broken references stay visible in their card.

## Size and sync

- At-capture stored bytes are capped at 100 MB per Register (see `capture.md`); referenced files are uncapped.
- All Registers containing image or file data — images, files, file references, and rich text with embedded attachments — are **Local-only Registers**: they never sync to iCloud and do not exist on other devices, even if placed on a synced Putboard (see `settings-sync.md`).
