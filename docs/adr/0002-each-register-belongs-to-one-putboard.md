# Each Register belongs to exactly one Register Bin

Every captured Register lives in exactly one Register Bin at a time. Captures land in Clipboard History, the built-in Register Bin bound by history capacity; moving a Register to a custom Register Bin removes it from Clipboard History. Custom Register Bins are manual, never populated automatically, and have unlimited capacity. This was chosen over letting a Register belong to several Register Bins because Register Bins are filing destinations, not labels; one owner makes capacity eviction and Clear Clipboard History unambiguous.

## Considered Options

- Many-to-many membership (a Register can sit in several Register Bins): rejected because capacity eviction and clearing semantics become ambiguous.
- Movable single owner (chosen): a Register can move between Register Bins but always has exactly one owner.
