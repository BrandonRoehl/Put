import AppKit
import CoreGraphics
import Foundation
import SwiftData
import SwiftUI
import Testing

@testable import Put

extension SwiftDataRegisterLoaderTests {
	@Test func searchedSummariesFetchOnlyLightweightIdentities() async throws {
		let store = try makeStore()
		let matching = try save(
			textRegister("Needle Match", time: 3, sourceApp: "Notes"),
			in: store
		)
		let other = try save(textRegister("Other", time: 2), in: store)
		_ = try save(textRegister("Third", time: 1), in: store)
		let fetches = RegisterFetchRecorder()
		let loader = SwiftDataRegisterLoader(
			container: store.container,
			fetchObserver: { fetches.record($0) }
		)

		let unsearched = try await loader.summaries(
			onRegisterBin: historyID,
			matching: ""
		)
		let unsearchedSummaries = fetches.observations.filter {
			if case .summaries = $0.purpose { return true }
			return false
		}
		#expect(unsearchedSummaries.count == 1)
		#expect(unsearchedSummaries.first?.properties == ["id", "entryTime"])
		#expect(unsearched.active.count == 3)

		let searched = try await loader.summaries(
			onRegisterBin: historyID,
			matching: "needle"
		)
		#expect(searched.visible.map(\.id) == [matching.id])
		#expect(searched.active.map(\.id).contains(other.id))
		let searchedFetches = fetches.observations.filter {
			if case .summaries(let query) = $0.purpose {
				return query == "needle"
			}
			return false
		}
		#expect(searchedFetches.count == 2)
		#expect(
			searchedFetches.allSatisfy { $0.properties == ["id", "entryTime"] }
		)
		#expect(
			searchedFetches.allSatisfy { observation in
				let properties = observation.properties ?? []
				return !properties.contains("searchableText")
					&& !properties.contains("snapshotPayload")
					&& !properties.contains("localPayload")
					&& !properties.contains("localMetadataPayload")
			}
		)
		#expect(searchedFetches.map(\.resultCount) == [3, 1])
	}

	@Test func largeIdentityFixtureAvoidsMaterializingSearchableText()
		async throws
	{
		let store = try makeStore()
		let count = 100_000
		let targetIndex = 54_321
		let targetID = UUID(uuidString: "00000000-0000-0000-0000-000000054321")!
		let context = store.context
		for index in 0..<count {
			let date = base.addingTimeInterval(Double(index) * 0.001)
			context.insert(
				Register(
					id: index == targetIndex ? targetID : UUID(),
					registerBinID: historyID,
					kindRawValue: RegisterKind.text.rawValue,
					text: nil,
					searchableText: index == targetIndex
						? "Unique Scale Needle"
						: "Scale Row \(index)",
					isSyncEligible: true,
					captureTime: date,
					entryTime: date,
					updatedAt: date
				)
			)
		}
		try context.save()

		let fetches = RegisterFetchRecorder()
		let loader = SwiftDataRegisterLoader(
			container: store.container,
			fetchObserver: { fetches.record($0) }
		)
		let result = try await loader.summaries(
			onRegisterBin: historyID,
			matching: "unique scale needle"
		)

		#expect(result.visible.map(\.id) == [targetID])
		#expect(result.active.count == count)
		let summaryFetches = fetches.observations.filter {
			if case .summaries = $0.purpose { return true }
			return false
		}
		#expect(summaryFetches.count == 2)
		#expect(
			summaryFetches.allSatisfy { $0.properties == ["id", "entryTime"] }
		)
		#expect(summaryFetches.map(\.resultCount) == [count, 1])
	}
}
