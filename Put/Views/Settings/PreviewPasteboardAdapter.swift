#if DEBUG
	import AppKit

	/// In-memory pasteboard used by previews and the isolated UI-test Settings fixture.
	final class PreviewPasteboardAdapter: PasteboardAdapter {
		private(set) var changeCount = 0
		private(set) var writtenSnapshots: [PasteboardSnapshot] = []
		private(set) var recordedOwnWrites: [Int] = []

		func readSnapshot() throws -> PasteboardSnapshot? {
			writtenSnapshots.last
		}

		@discardableResult
		func write(_ snapshot: PasteboardSnapshot) throws -> Int {
			guard !snapshot.isEmpty else {
				throw PasteboardWriteError.emptySnapshot
			}
			changeCount += 1
			writtenSnapshots.append(snapshot)
			return changeCount
		}

		func recordOwnWrite(_ changeCount: Int) {
			recordedOwnWrites.append(changeCount)
		}
	}
#endif
