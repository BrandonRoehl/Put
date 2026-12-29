# Each Register belongs to exactly one Putboard

Every captured Register lives in exactly one Putboard at a time. Captures land in Clipboard History, the built-in Putboard bound by history capacity; moving a Register to a custom Putboard removes it from Clipboard History. Custom Putboards are manual, never populated automatically, and have unlimited capacity. This was chosen over letting a Register belong to several Putboards because Putboards are filing destinations, not labels; one owner makes capacity eviction and Clear Clipboard History unambiguous.

## Considered Options

- Many-to-many membership (a Register can sit in several Putboards): rejected because capacity eviction and clearing semantics become ambiguous.
- Movable single owner (chosen): a Register can move between Putboards but always has exactly one owner.
