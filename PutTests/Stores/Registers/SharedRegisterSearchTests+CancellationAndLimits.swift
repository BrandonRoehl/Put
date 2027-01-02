import Foundation
import SwiftData
import Testing

@testable import Put

extension SharedRegisterSearchTests {
	@Test func cancellingAfterOrderingFetchSkipsPreviewFetch() async throws {
		let store = try IntentFixtures.makeStore()
		let history = RegisterBinIdentifiers.clipboardHistory
		for index in 0..<5 {
			ExternalRegisterSearchTestSupport.insert(
				into: store,
				boardID: history,
				text: "Needle \(index)",
				entryTime: IntentFixtures.baseTime.addingTimeInterval(
					Double(index)
				)
			)
		}
		try store.context.save()
		let fetches = RegisterFetchRecorder()
		store.search = SwiftDataRegisterSearch(
			container: store.container,
			fetchObserver: { observation in
				fetches.record(observation)
				if case .searchOrdering = observation.purpose {
					withUnsafeCurrentTask { $0?.cancel() }
				}
			}
		)
		let intents = PutIntentService(
			store: store,
			access: FakeRegisterBinAccess()
		)
		await #expect(throws: CancellationError.self) {
			_ = try await Task {
				try await intents.matchingRegisters(
					matching: "needle",
					limit: 1
				)
			}.value
		}
		#expect(
			fetches.observations.filter {
				if case .searchOrdering = $0.purpose { return true }
				return false
			}.count == 1
		)
		#expect(
			fetches.observations.filter {
				if case .searchPreview = $0.purpose { return true }
				return false
			}.isEmpty
		)
	}

	@Test func zeroLimitSkipsFetchesWhileKindAndEmptyQueryStayBounded()
		async throws
	{
		let store = try IntentFixtures.makeStore()
		let work = try store.createRegisterBin(
			name: "Work",
			color: .green,
			at: IntentFixtures.baseTime
		)
		let history = RegisterBinIdentifiers.clipboardHistory
		for index in 0..<12 {
			ExternalRegisterSearchTestSupport.insert(
				into: store,
				boardID: index.isMultiple(of: 2) ? history : work.id,
				kind: index.isMultiple(of: 4) ? .link : .text,
				text: "Bulk \(index)",
				entryTime: IntentFixtures.baseTime.addingTimeInterval(
					Double(index)
				)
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

		#expect(
			try await intents.searchRegisters(query: "", limit: 0).isEmpty
		)
		let zeroRequest = RegisterSearchRequest(
			scope: .ordered([history, work.id]),
			query: "",
			kind: nil,
			limit: 0
		)
		#expect(try await store.registerMatches(zeroRequest).isEmpty)
		#expect(fetches.observations.isEmpty)

		let beforeKind = fetches.observations.count
		let links = try await intents.searchRegisters(
			query: "",
			kind: .link,
			limit: 10
		)
		#expect(links.count == 3)
		ExternalRegisterSearchTestSupport.assertBoundedFetches(
			Array(fetches.observations.dropFirst(beforeKind)),
			query: "",
			orderingRows: 3,
			previewRows: 3,
			limit: 10
		)

		let beforeEmpty = fetches.observations.count
		let emptyQuery = try await intents.matchingRegisters(
			matching: "",
			limit: 5
		)
		#expect(emptyQuery.count == 5)
		ExternalRegisterSearchTestSupport.assertBoundedFetches(
			Array(fetches.observations.dropFirst(beforeEmpty)),
			query: "",
			orderingRows: 12,
			previewRows: 5,
			limit: 5
		)

		let beforeMCP = fetches.observations.count
		let mcpLinks =
			try await ExternalRegisterSearchTestSupport.mcpRegisterIDs(
				mcp,
				arguments: [
					"query": .string(""), "kind": .string("link"),
					"limit": .integer(10),
				]
			)
		#expect(mcpLinks.count == 3)
		ExternalRegisterSearchTestSupport.assertBoundedFetches(
			Array(fetches.observations.dropFirst(beforeMCP)),
			query: "",
			orderingRows: 3,
			previewRows: 3,
			limit: 10
		)
	}
}
