import Foundation
import SwiftData
import Testing

@testable import Put

extension SharedRegisterSearchTests {
	@Test func externalSearchTiesAcrossCutoffPreserveConsumerOrdering()
		async throws
	{
		let store = try IntentFixtures.makeStore()
		let work = try store.createRegisterBin(
			name: "Work",
			color: .blue,
			at: IntentFixtures.baseTime
		)
		let history = RegisterBinIdentifiers.clipboardHistory
		let lowID = UUID(
			uuidString: "00000000-0000-0000-0000-000000000001"
		)!
		let middleID = UUID(
			uuidString: "00000000-0000-0000-0000-0000000000A1"
		)!
		let highID = UUID(
			uuidString: "00000000-0000-0000-0000-0000000000F1"
		)!
		let tie = IntentFixtures.baseTime
		// Insert in an order that is neither consumer's tie order.
		ExternalRegisterSearchTestSupport.insert(
			into: store,
			id: lowID,
			boardID: work.id,
			text: "Tie Needle Low",
			entryTime: tie
		)
		ExternalRegisterSearchTestSupport.insert(
			into: store,
			id: middleID,
			boardID: history,
			text: "Tie Needle Middle",
			entryTime: tie
		)
		ExternalRegisterSearchTestSupport.insert(
			into: store,
			id: highID,
			boardID: history,
			text: "Tie Needle High",
			entryTime: tie
		)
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
				scope: [history, work.id],
				query: "",
				mcpTieBreak: false
			)
		let mcpReference = try ExternalRegisterSearchTestSupport.referenceOrder(
			store: store,
			scope: [history, work.id],
			query: "",
			mcpTieBreak: true
		)
		#expect(intentReference == [middleID, highID, lowID])
		#expect(mcpReference == [lowID, middleID, highID])

		let beforeIntent = fetches.observations.count
		let intentIDs = try await intents.searchRegisters(
			query: "",
			limit: 2
		).map(\.id)
		#expect(intentIDs == [middleID, highID])
		ExternalRegisterSearchTestSupport.assertBoundedFetches(
			Array(fetches.observations.dropFirst(beforeIntent)),
			query: "",
			orderingRows: 3,
			previewRows: 2,
			limit: 2
		)

		let beforeMCP = fetches.observations.count
		let mcpIDs = try await ExternalRegisterSearchTestSupport.mcpRegisterIDs(
			mcp,
			arguments: ["limit": .integer(2)]
		)
		#expect(mcpIDs == [lowID.uuidString, middleID.uuidString])
		ExternalRegisterSearchTestSupport.assertBoundedFetches(
			Array(fetches.observations.dropFirst(beforeMCP)),
			query: "",
			orderingRows: 3,
			previewRows: 2,
			limit: 2
		)

		let beforeLatest = fetches.observations.count
		let latest = try #require(try await intents.latestRegister())
		#expect(latest.id == middleID)
		ExternalRegisterSearchTestSupport.assertBoundedFetches(
			Array(fetches.observations.dropFirst(beforeLatest)),
			query: "",
			orderingRows: 3,
			previewRows: 1,
			limit: 1
		)
	}
}
