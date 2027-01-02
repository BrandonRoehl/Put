import Carbon
import Foundation
import Testing

@testable import Put

enum RegisterBinStoreSaveError: Error, Equatable {
	case failed
}

struct RegisterBinStoreTests {
	func makeStoreWithHistory() throws -> SwiftDataPutStore {
		let store = try StorageFixtures.makeStore()
		try store.saveRegisterBin(
			.clipboardHistory(updatedAt: CaptureTestSupport.baseTime)
		)
		return store
	}

	func orderedID(_ index: Int) -> UUID {
		UUID(
			uuidString: String(
				format: "30000000-0000-0000-0000-%012d",
				index
			)
		)!
	}

	func saveText(
		_ text: String,
		id: UUID = UUID(),
		on boardID: UUID,
		entry: Date,
		capture: Date? = nil,
		updatedAt: Date? = nil,
		in store: SwiftDataPutStore
	) throws -> RegisterSnapshot {
		let register = RegisterSnapshot(
			id: id,
			registerBinID: boardID,
			kind: .text,
			text: text,
			isSyncEligible: true,
			captureTime: capture ?? entry,
			entryTime: entry,
			updatedAt: updatedAt ?? entry
		)
		try store.saveRegister(register)
		return register
	}

	func seedFutureHistory(
		_ count: Int,
		entry: Date,
		staggerBy step: TimeInterval = 0,
		in store: SwiftDataPutStore
	) throws -> [RegisterSnapshot] {
		try (0..<count).map { index in
			try saveText(
				"Existing \(index)",
				id: orderedID(index),
				on: RegisterBinIdentifiers.clipboardHistory,
				entry: entry.addingTimeInterval(Double(index) * step),
				capture: CaptureTestSupport.baseTime.addingTimeInterval(
					Double(index)
				),
				in: store
			)
		}
	}
}
