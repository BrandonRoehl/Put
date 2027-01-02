import Foundation
import SwiftData
import Testing

@testable import Put

struct SwiftDataRegisterLoaderBackfillTests {
	let base = CaptureTestSupport.baseTime
	let historyID = RegisterBinIdentifiers.clipboardHistory

	func makeStore() throws -> SwiftDataPutStore {
		let store = try StorageFixtures.makeStore()
		try store.saveRegisterBin(.clipboardHistory(updatedAt: base))
		return store
	}

	@discardableResult
	func seedLegacyHistory(
		in store: SwiftDataPutStore,
		count: Int,
		text: (Int) -> String,
		sourceApp: ((Int) -> String?)? = nil
	) throws -> [UUID] {
		var ids: [UUID] = []
		for index in 0..<count {
			let id = UUID()
			ids.append(id)
			try SearchBackfillFixtures.insertLegacy(
				into: store,
				id: id,
				text: text(index),
				sourceAppName: sourceApp?(index),
				entryTime: base.addingTimeInterval(Double(index))
			)
		}
		try store.context.save()
		return ids
	}

	func summaryObservation(
		_ observations: [RegisterFetchObservation],
		query: String
	) -> RegisterFetchObservation? {
		observations.first {
			if case .summaries(let observedQuery) = $0.purpose {
				return observedQuery == query
			}
			return false
		}
	}
}
