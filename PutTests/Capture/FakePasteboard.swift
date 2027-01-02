import Foundation

@testable import Put

final class FakePasteboard: PasteboardAdapter {
	var changeCount: Int = 0
	var snapshot: PasteboardSnapshot?
	var readError: PasteboardReadError?
	var writeError: PasteboardWriteError?
	var onRead: (() -> Void)?
	private(set) var readCount = 0
	private(set) var writtenSnapshots: [PasteboardSnapshot] = []
	private(set) var writesOnMainThread: [Bool] = []

	func provide(_ snapshot: PasteboardSnapshot?) {
		self.snapshot = snapshot
		changeCount += 1
	}

	func readSnapshot() throws -> PasteboardSnapshot? {
		readCount += 1
		onRead?()
		if let readError { throw readError }
		return snapshot
	}

	@discardableResult
	func write(_ snapshot: PasteboardSnapshot) throws -> Int {
		if let writeError { throw writeError }
		guard !snapshot.isEmpty else {
			throw PasteboardWriteError.emptySnapshot
		}
		writtenSnapshots.append(snapshot)
		writesOnMainThread.append(testIsMainThread())
		self.snapshot = snapshot
		changeCount += 1
		return changeCount
	}
}
