import Carbon
import Foundation
import Testing

@testable import Put

struct RegisterBinStoreTests {
	func makeStoreWithHistory() throws -> SwiftDataPutStore {
		let store = try StorageFixtures.makeStore()
		try store.saveRegisterBin(
			.clipboardHistory(updatedAt: CaptureTestSupport.baseTime)
		)
		return store
	}

	func saveText(
		_ text: String,
		on boardID: UUID,
		entry: Date,
		capture: Date? = nil,
		in store: SwiftDataPutStore
	) throws -> RegisterSnapshot {
		let register = RegisterSnapshot(
			id: UUID(),
			registerBinID: boardID,
			kind: .text,
			text: text,
			isSyncEligible: true,
			captureTime: capture ?? entry,
			entryTime: entry,
			updatedAt: entry
		)
		try store.saveRegister(register)
		return register
	}
}
