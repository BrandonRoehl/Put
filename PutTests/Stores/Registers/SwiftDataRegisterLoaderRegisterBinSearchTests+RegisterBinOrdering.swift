import Foundation
import Testing

@testable import Put

extension SwiftDataRegisterLoaderRegisterBinSearchTests {
	@Test
	func
		crossRegisterBinSearchOrdersByEntryTimeThenRegisterBinOrderThenStableID()
		async throws
	{
		let store = try makeStore()
		let boardA = try store.createRegisterBin(
			name: "A",
			color: .blue,
			at: base
		)
		let boardB = try store.createRegisterBin(
			name: "B",
			color: .green,
			at: base
		)
		let lowID = UUID(uuidString: "00000000-0000-0000-0000-000000000011")!
		let highID = UUID(uuidString: "00000000-0000-0000-0000-000000000022")!

		let h60 = textRegister(
			"Needle History 60",
			boardID: historyID,
			time: 60
		)
		let a60 = textRegister("Needle A 60", boardID: boardA.id, time: 60)
		let b60 = textRegister("Needle B 60", boardID: boardB.id, time: 60)
		let aTieLow = textRegister(
			"Needle A Tie Low",
			id: lowID,
			boardID: boardA.id,
			time: 40
		)
		let aTieHigh = textRegister(
			"Needle A Tie High",
			id: highID,
			boardID: boardA.id,
			time: 40
		)
		let b40 = textRegister("Needle B 40", boardID: boardB.id, time: 40)
		let a20 = textRegister("Needle A 20", boardID: boardA.id, time: 20)
		let b20 = textRegister("Needle B 20", boardID: boardB.id, time: 20)
		let noise = textRegister("Unrelated", boardID: boardA.id, time: 99)
		for register in [
			h60, a60, b60, aTieLow, aTieHigh, b40, a20, b20, noise,
		] {
			try store.saveRegister(register)
		}

		let fetches = RegisterFetchRecorder()
		let loader = SwiftDataRegisterLoader(
			container: store.container,
			fetchObserver: { fetches.record($0) }
		)

		let multi = try await loader.summaries(
			onRegisterBins: [historyID, boardA.id, boardB.id],
			matching: "needle"
		)
		#expect(
			multi.visible.map(\.id) == [
				h60.id, a60.id, b60.id, aTieLow.id, aTieHigh.id, b40.id, a20.id,
				b20.id,
			]
		)
		#expect(
			[
				h60.id, a60.id, b60.id, aTieLow.id, aTieHigh.id, b40.id, a20.id,
				b20.id,
			].allSatisfy { id in
				multi.visible.first { $0.id == id }?.registerBinID != nil
			}
		)
		#expect(multi.active.count == 9)
		#expect(multi.active.map(\.id) == [noise.id] + multi.visible.map(\.id))

		let summaryFetches = fetches.observations.filter {
			if case .summaries = $0.purpose { return true }
			return false
		}
		#expect(summaryFetches.count == 2)
		#expect(
			summaryFetches.allSatisfy {
				$0.properties == ["id", "entryTime", "registerBinID"]
			}
		)
		#expect(
			summaryFetches.allSatisfy { observation in
				let properties = observation.properties ?? []
				return !properties.contains("searchableText")
					&& !properties.contains("snapshotPayload")
					&& !properties.contains("localPayload")
					&& !properties.contains("localMetadataPayload")
			}
		)
		#expect(summaryFetches.map(\.resultCount) == [9, 8])

		let onlyAB = try await loader.summaries(
			onRegisterBins: [boardA.id, boardB.id],
			matching: "needle"
		)
		#expect(
			onlyAB.visible.map(\.id) == [
				a60.id, b60.id, aTieLow.id, aTieHigh.id, b40.id, a20.id, b20.id,
			]
		)
		#expect(!onlyAB.visible.contains { $0.id == h60.id })

		let onlyB = try await loader.summaries(
			onRegisterBins: [boardB.id],
			matching: "needle"
		)
		#expect(onlyB.visible.map(\.id) == [b60.id, b40.id, b20.id])
		#expect(onlyB.visible.allSatisfy { $0.registerBinID == boardB.id })

		let singleA = try await loader.summaries(
			onRegisterBin: boardA.id,
			matching: "needle"
		)
		#expect(
			singleA.visible.map(\.id) == [
				a60.id, aTieLow.id, aTieHigh.id, a20.id,
			]
		)
		#expect(singleA.visible.allSatisfy { $0.registerBinID == boardA.id })
	}

	@Test func emptyScopeReturnsEmptyWithoutStorageFetches() async throws {
		let store = try makeStore()
		let fetches = RegisterFetchRecorder()
		let loader = SwiftDataRegisterLoader(
			container: store.container,
			fetchObserver: { fetches.record($0) }
		)
		let result = try await loader.summaries(
			onRegisterBins: [],
			matching: "needle"
		)
		#expect(result.active.isEmpty)
		#expect(result.visible.isEmpty)
		#expect(fetches.observations.isEmpty)
	}
}
