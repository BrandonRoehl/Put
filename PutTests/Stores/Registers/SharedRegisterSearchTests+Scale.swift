import Foundation
import SwiftData
import Testing

@testable import Put

extension SharedRegisterSearchTests {
	@Test func boundedExternalSearchAt100kMatchesLoadsTextOnlyForWinners()
		async throws
	{
		let store = try IntentFixtures.makeStore()
		let history = RegisterBinIdentifiers.clipboardHistory
		let count = 100_000
		var ids: [UUID] = []
		ids.reserveCapacity(count)
		for index in 0..<count {
			let id = UUID()
			ids.append(id)
			ExternalRegisterSearchTestSupport.insert(
				into: store,
				id: id,
				boardID: history,
				text: "Scale Needle \(index)",
				entryTime: IntentFixtures.baseTime.addingTimeInterval(
					Double(index) * 0.001
				)
			)
		}
		try store.context.save()
		let fetches = RegisterFetchRecorder()
		store.search = SwiftDataRegisterSearch(
			container: store.container,
			fetchObserver: { fetches.record($0) }
		)
		let intents = PutIntentService(
			store: store,
			access: FakeRegisterBinAccess()
		)

		for limit in [1, 20, 50] {
			let before = fetches.observations.count
			let result = try await intents.searchRegisters(
				query: "scale needle",
				limit: limit
			)
			#expect(result.map(\.id) == ids.suffix(limit).reversed())
			ExternalRegisterSearchTestSupport.assertBoundedFetches(
				Array(fetches.observations.dropFirst(before)),
				query: "scale needle",
				orderingRows: count,
				previewRows: limit,
				limit: limit
			)
		}
	}
}
