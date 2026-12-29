# Clipboard History

**Clipboard History** is the built-in Putboard.

- Always the first tab; undeletable, unrenameable, unrecolorable, and not reorderable.
- Every accepted capture lands here automatically; it is the only Putboard that receives Registers automatically.
- It is the only Putboard bound by **history capacity**: 100 / 1,000 / 10,000 / 100,000 Registers, default 1,000.
- Ordered newest-captured first.
- When capacity is exceeded (via capture or lowering the setting), the oldest Registers in Clipboard History are evicted until within capacity.
- Moving a Register out of Clipboard History to a custom Putboard removes it from Clipboard History (1:1 ownership, see ADR-0002). Moving it back re-enters Clipboard History and may trigger capacity eviction.
- Deleting a non-empty custom Putboard moves its Registers back into Clipboard History (oldest-first eviction applies if needed).
- "Clear Clipboard History" (General) asks for confirmation and removes every Register currently in Clipboard History; Registers on other Putboards are untouched.
- Capturing is never blocked by history capacity; overflow simply evicts oldest.
