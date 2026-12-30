# Clipboard History

**Clipboard History** is the built-in Register Bin.

- Always the first tab; undeletable, unrenameable, unrecolorable, not reorderable, and cannot be locked. It is always accessible, and any stored lock entry for Clipboard History is ignored/pruned.
- Every accepted local capture lands here automatically; it is the only Register Bin that receives Registers automatically.
- Its sync-eligible Registers participate in iCloud Sync along with custom Register Bins. Remote imports are matched by stable identity only, never content-deduplicated.
- It is the only Register Bin bound by **history capacity**: 100 / 1,000 / 10,000 / 100,000 Registers, default 1,000.
- Ordered newest-entered first. New captures enter at capture time, consecutive duplicate coalescing refreshes entry time, and a moved-back Register enters at move time while retaining its original capture timestamp.
- When capacity is exceeded (via capture, remote import, move-back, or lowering the setting), the oldest-entered Registers in Clipboard History are evicted until within capacity.
- While iCloud Sync is enabled, history capacity is the one synchronized app setting. Eviction of a sync-eligible Register propagates everywhere; eviction of a Local-only Register stays on the device holding it.
- Moving a Register out of Clipboard History to a custom Register Bin removes it from Clipboard History (1:1 ownership, see ADR-0002). Moving it back re-enters Clipboard History and may trigger capacity eviction.
- Deleting a non-empty custom Register Bin moves its Registers back into Clipboard History (oldest-entered eviction applies if needed).
- "Clear Clipboard History" (General) asks for confirmation and removes every Register currently in that device's Clipboard History; Registers on custom Register Bins are untouched. Sync-eligible deletions propagate, while Local-only Registers on other devices remain there.
- Capturing is never blocked by history capacity; overflow simply evicts oldest-entered Registers.
