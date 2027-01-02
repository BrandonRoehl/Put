import Foundation
import SwiftData
import Testing

@testable import Put

struct SwiftDataRegisterLoaderCancellationTests {
	let base = CaptureTestSupport.baseTime
	let historyID = RegisterBinIdentifiers.clipboardHistory

	func makeStore() throws -> SwiftDataPutStore {
		let store = try StorageFixtures.makeStore()
		try store.saveRegisterBin(.clipboardHistory(updatedAt: base))
		return store
	}

	func saveText(
		_ text: String,
		time: TimeInterval,
		in store: SwiftDataPutStore
	) throws
		-> RegisterSnapshot
	{
		let date = base.addingTimeInterval(time)
		let snapshot = RegisterSnapshot(
			id: UUID(),
			registerBinID: historyID,
			kind: .text,
			text: text,
			isSyncEligible: true,
			captureTime: date,
			entryTime: date,
			updatedAt: date
		)
		try store.saveRegister(snapshot)
		return snapshot
	}
}
