import Foundation
import SwiftData
import Testing

@testable import Put

extension SharedRegisterSearchTests {
	@Test
	func boundedExternalSearchLoadsOnlyLightweightOrderingAndWinnerPreviewRows()
		async throws
	{
		let store = try IntentFixtures.makeStore()
		let work = try store.createRegisterBin(
			name: "Work",
			color: .blue,
			at: IntentFixtures.baseTime
		)
		let history = RegisterBinIdentifiers.clipboardHistory
		let boards = [history, work.id]
		let count = 120
		for index in 0..<count {
			let date = IntentFixtures.baseTime.addingTimeInterval(
				Double(index)
			)
			ExternalRegisterSearchTestSupport.insert(
				into: store,
				boardID: index.isMultiple(of: 2) ? history : work.id,
				text: "Needle \(index)",
				entryTime: date
			)
		}
		try store.context.save()
		let fetches = RegisterFetchRecorder()
		store.search = SwiftDataRegisterSearch(
			container: store.container,
			fetchObserver: { fetches.record($0) }
		)
		let access = FakeRegisterBinAccess()
		let intents = PutIntentService(store: store, access: access)
		let mcp = PutMCPToolService(store: store, access: access)
		let intentReference =
			try ExternalRegisterSearchTestSupport.referenceOrder(
				store: store,
				scope: boards,
				query: "needle",
				mcpTieBreak: false
			)
		let mcpReference = try ExternalRegisterSearchTestSupport.referenceOrder(
			store: store,
			scope: boards,
			query: "needle",
			mcpTieBreak: true
		)

		for limit in [1, 20, 50] {
			let beforeIntent = fetches.observations.count
			let intentIDs = try await intents.searchRegisters(
				query: "needle",
				limit: limit
			).map(\.id)
			#expect(intentIDs == Array(intentReference.prefix(limit)))
			ExternalRegisterSearchTestSupport.assertBoundedFetches(
				Array(fetches.observations.dropFirst(beforeIntent)),
				query: "needle",
				orderingRows: count,
				previewRows: limit,
				limit: limit
			)

			let beforeMCP = fetches.observations.count
			let mcpIDs =
				try await ExternalRegisterSearchTestSupport.mcpRegisterIDs(
					mcp,
					arguments: [
						"query": .string("needle"), "limit": .integer(limit),
					]
				)
			#expect(
				mcpIDs == Array(mcpReference.prefix(limit)).map(\.uuidString)
			)
			ExternalRegisterSearchTestSupport.assertBoundedFetches(
				Array(fetches.observations.dropFirst(beforeMCP)),
				query: "needle",
				orderingRows: count,
				previewRows: limit,
				limit: limit
			)
		}
	}
}
