import AppIntents
import Foundation
import SwiftData
import Testing

@testable import Put

extension EntityQueryTests {
	@Test
	func suggestedEntitiesBoundPreviewReadsWhileStringSearchRemainsUncapped()
		async throws
	{
		let store = try IntentFixtures.makeStore()
		let work = try store.createRegisterBin(
			name: "Work",
			color: .blue,
			at: IntentFixtures.baseTime
		)
		let history = RegisterBinIdentifiers.clipboardHistory
		let count = 230
		for index in 0..<count {
			ExternalRegisterSearchTestSupport.insert(
				into: store,
				boardID: index.isMultiple(of: 2) ? history : work.id,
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
		let services = PutAppServices(
			store: store,
			access: FakeRegisterBinAccess()
		)
		let query = RegisterEntityQuery(services: services)
		let reference = try ExternalRegisterSearchTestSupport.referenceOrder(
			store: store,
			scope: [history, work.id],
			query: "",
			mcpTieBreak: false
		)

		let beforeSuggested = fetches.observations.count
		let suggested = try await query.suggestedEntities()
		#expect(
			suggested.map(\.id)
				== Array(reference.prefix(RegisterEntityQuery.suggestedLimit))
		)
		let suggestedFetches = Array(
			fetches.observations.dropFirst(beforeSuggested)
		).filter {
			switch $0.purpose {
			case .searchOrdering, .searchPreview: true
			default: false
			}
		}
		#expect(suggestedFetches.count == 2)
		#expect(suggestedFetches.first?.purpose == .searchOrdering(query: ""))
		#expect(
			suggestedFetches.first?.properties
				== ExternalRegisterSearchTestSupport.orderingProperties
		)
		#expect(suggestedFetches.first?.resultCount == count)
		#expect(
			suggestedFetches.last?.purpose
				== .searchPreview(query: "")
		)
		#expect(suggestedFetches.last?.resultCount == 20)
		ExternalRegisterSearchTestSupport.assertNoExpensiveProperties(
			suggestedFetches
		)

		let beforeAll = fetches.observations.count
		let all = try await query.entities(matching: "bulk")
		#expect(all.map(\.id) == reference)
		let allFetches = Array(fetches.observations.dropFirst(beforeAll))
		let ordering = allFetches.filter {
			if case .searchOrdering = $0.purpose { return true }
			return false
		}
		let preview = allFetches.filter {
			if case .searchPreview = $0.purpose { return true }
			return false
		}
		#expect(ordering.count == 1)
		#expect(ordering.first?.resultCount == count)
		#expect(preview.count == 3)
		#expect(preview.map(\.resultCount) == [100, 100, 30])
		#expect(
			preview.allSatisfy {
				$0.properties
					== ExternalRegisterSearchTestSupport.previewProperties
					&& $0.fetchLimit == nil
			}
		)
	}
}
