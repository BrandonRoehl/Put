import Foundation
import Testing

@testable import Put

struct HistoryCapacityAtomicityTests {
	let base = StorageFixtures.timestamp
	let historyID = RegisterBinIdentifiers.clipboardHistory

	func register(
		text: String,
		on boardID: UUID,
		at date: Date
	) -> RegisterSnapshot {
		RegisterSnapshot(
			id: UUID(),
			registerBinID: boardID,
			kind: .text,
			text: text,
			isSyncEligible: true,
			captureTime: date,
			entryTime: date,
			updatedAt: date
		)
	}

	func makeStore(
		historyCount: Int,
		customCount: Int = 3
	) throws -> (store: SwiftDataPutStore, customID: UUID) {
		let store = try StorageFixtures.makeStore()
		try store.saveRegisterBin(.clipboardHistory(updatedAt: base))
		let custom = try store.createRegisterBin(
			name: "Keep",
			color: .green,
			at: base
		)
		for index in 0..<historyCount {
			try store.saveRegister(
				register(
					text: "history \(index)",
					on: historyID,
					at: base.addingTimeInterval(Double(index))
				)
			)
		}
		for index in 0..<customCount {
			try store.saveRegister(
				register(
					text: "custom \(index)",
					on: custom.id,
					at: base.addingTimeInterval(Double(index))
				)
			)
		}
		return (store, custom.id)
	}
}
