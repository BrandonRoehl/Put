import Foundation
import Testing

@testable import Put

extension OverlayMultiSelectTests {
	@Test func hundredThousandRegisterFixtureReusesOrderingAcrossDrags()
		async throws
	{
		let count = 100_000
		let historyID = RegisterBinIdentifiers.clipboardHistory
		let ids = (0..<count).map { _ in UUID() }
		let summaries = ids.map {
			RegisterSummary(id: $0, registerBinID: historyID)
		}
		let loadedRanges = [0..<11, 49_989..<50_001, 99_989..<100_000]
		var loaded: [UUID: LoadedRegister] = [:]
		loaded.reserveCapacity(loadedRanges.map(\.count).reduce(0, +))
		for range in loadedRanges {
			for id in ids[range] {
				loaded[id] = fixtureLoadedRegister(id: id)
			}
		}
		let loader = FakeRegisterLoader(active: summaries, loaded: loaded)
		let overlay = OverlayStore(loader: loader)
		overlay.markPresented()
		await overlay.waitForPendingSummaryLoad()
		#expect(overlay.visibleRegisterSummaries.count == count)

		let viewportRanges = [
			0..<10, 49_990..<50_000, 99_990..<100_000,
		]
		for range in viewportRanges {
			await overlay.setVisibleRange(range)
			let prepared = overlay.preparedRegisterIndexRange
			#expect(prepared.count <= range.count + 2)
			#expect(await loader.batchRequests.last == Array(ids[prepared]))
		}
		let batches = await loader.batchRequests
		#expect(batches.count == viewportRanges.count)
		#expect(batches.allSatisfy { $0.count <= 12 })

		let smallSelection = RegisterSelection(
			selectedIDs: [ids[0], ids[50_000], ids[99_999]],
			focusedID: ids[99_999]
		)
		overlay.selection = smallSelection
		let beforeSmall = overlay.selectionOrderingPassCount
		let smallOrder = overlay.selectedRegisterIDsInVisibleOrder
		#expect(smallOrder == [ids[0], ids[50_000], ids[99_999]])
		#expect(overlay.selectionOrderingPassCount == beforeSmall + 1)
		let smallPasses = overlay.selectionOrderingPassCount
		let smallSelected = try #require(
			overlay.loadedRegister(for: ids[99_999])
		)
		#expect(
			overlay.dragPayload(for: smallSelected.snapshot).internalPayload
				== .registers(smallOrder)
		)
		let smallUnselected = try #require(
			overlay.loadedRegister(for: ids[99_990])
		)
		#expect(
			overlay.dragPayload(for: smallUnselected.snapshot).internalPayload
				== .register(ids[99_990])
		)
		#expect(overlay.selectionOrderingPassCount == smallPasses)

		let largeIDs = Set(
			ids.enumerated().compactMap { index, id in
				index.isMultiple(of: 2) ? id : nil
			}
		)
		overlay.selection = RegisterSelection(
			selectedIDs: largeIDs,
			focusedID: ids[0]
		)
		let beforeLarge = overlay.selectionOrderingPassCount
		let largeOrder = overlay.selectedRegisterIDsInVisibleOrder
		#expect(largeOrder.count == 50_000)
		#expect(largeOrder.first == ids[0])
		#expect(largeOrder.last == ids[99_998])
		#expect(overlay.selectionOrderingPassCount == beforeLarge + 1)
		let largePasses = overlay.selectionOrderingPassCount
		let largeSelected = try #require(
			overlay.loadedRegister(for: ids[99_990])
		)
		#expect(
			overlay.dragPayload(for: largeSelected.snapshot).internalPayload
				== .registers(largeOrder)
		)
		let largeUnselected = try #require(
			overlay.loadedRegister(for: ids[99_989])
		)
		#expect(
			overlay.dragPayload(for: largeUnselected.snapshot).internalPayload
				== .register(ids[99_989])
		)
		#expect(overlay.selectedRegisterIDsInVisibleOrder.count == 50_000)
		#expect(overlay.selectionOrderingPassCount == largePasses)
	}
}

extension OverlayMultiSelectTests {
	private func fixtureLoadedRegister(id: UUID) -> LoadedRegister {
		let snapshot = RegisterSnapshot(
			id: id,
			registerBinID: RegisterBinIdentifiers.clipboardHistory,
			kind: .text,
			text: "Fixture",
			isSyncEligible: true,
			captureTime: Date(timeIntervalSince1970: 0),
			entryTime: Date(timeIntervalSince1970: 0),
			updatedAt: Date(timeIntervalSince1970: 0)
		)
		return RegisterCardPresentationBuilder.make(
			register: snapshot,
			missingReferences: []
		)
	}
}
