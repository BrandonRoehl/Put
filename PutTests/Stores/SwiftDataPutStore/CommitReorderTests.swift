import Foundation
import Testing

@testable import Put

struct CommitReorderTests {
	enum SaveError: Error { case failed }

	let base = CaptureTestSupport.baseTime

	func seed(
		_ store: SwiftDataPutStore,
		boardID: UUID,
		text: String,
		offset: Double
	)
		throws -> RegisterSnapshot
	{
		let time = base.addingTimeInterval(offset)
		let register = RegisterSnapshot(
			id: UUID(),
			registerBinID: boardID,
			kind: .text,
			text: text,
			isSyncEligible: true,
			captureTime: time,
			entryTime: time,
			updatedAt: time
		)
		try store.saveRegister(register)
		return register
	}
}
