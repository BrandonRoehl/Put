import Foundation
import SwiftData
import Testing

@testable import Put

extension OverlayLazyLoadingTests {
	@Test func offscreenActionsOutsidePreparedWindowLoadSnapshotsOnDemand()
		async throws
	{
		let ids = (0..<6).map { _ in UUID() }
		let loader = FakeRegisterLoader(
			active: ids.map(summary),
			loaded: Dictionary(
				uniqueKeysWithValues: ids.enumerated().map { index, id in
					(id, loadedRegister(id: id, text: "R\(index)"))
				}
			)
		)
		var committed: [UUID] = []
		let overlay = OverlayStore(loader: loader)
		overlay.onCommit = { committed.append($0.id) }
		overlay.markPresented()
		await overlay.waitForPendingSummaryLoad()
		await overlay.setVisibleRange(0..<2)
		#expect(overlay.preparedRegisterIndexRange == 0..<3)
		#expect(await loader.presentationBuilds == 3)

		for _ in 0..<3 {
			overlay.selectNext()
		}
		let selected = await overlay.commitSelectedLazily()
		let quickPasted = await overlay.quickPasteLazily(slot: 5)
		let card = await overlay.commitLazily(registerID: ids[5])

		#expect(selected?.id == ids[3])
		#expect(quickPasted?.id == ids[4])
		#expect(card?.id == ids[5])
		#expect(committed == [ids[3], ids[4], ids[5]])
		#expect(
			await loader.singleSnapshotRequests == [ids[3], ids[4], ids[5]]
		)
		#expect(await loader.healthChecks == [ids[3], ids[4], ids[5]])
		#expect(await loader.batchRequests.count == 1)
		#expect(await loader.presentationBuilds == 3)
		#expect(overlay.loadedRegister(for: ids[3]) == nil)
		#expect(overlay.loadedRegister(for: ids[4]) == nil)
		#expect(overlay.loadedRegister(for: ids[5]) == nil)
	}

	@Test
	func
		commitAndQuickPasteFetchOffscreenRegistersOnDemandAndRespectMissingReferences()
		async throws
	{
		let ids = (0..<10).map { _ in UUID() }
		let summaries = ids.map(summary)
		var loaded: [UUID: LoadedRegister] = [:]
		for (index, id) in ids.enumerated() {
			loaded[id] = loadedRegister(id: id, text: "R\(index + 1)")
		}
		loaded[ids[8]] = loadedRegister(
			id: ids[8],
			text: "R9",
			missingReferences: [
				MissingFileReference(index: 0, displayName: "gone.txt")
			]
		)
		let loader = FakeRegisterLoader(
			active: summaries,
			loaded: loaded,
			healthResults: [ids[8]: false]
		)
		var committed: [UUID] = []
		let overlay = OverlayStore(loader: loader)
		overlay.onCommit = { committed.append($0.id) }
		overlay.markPresented()
		await overlay.waitForPendingSummaryLoad()
		overlay.selectNext()

		let blocked = await overlay.quickPasteLazily(slot: 9)
		#expect(blocked == nil)
		#expect(committed.isEmpty)
		#expect(await loader.singleSnapshotRequests.contains(ids[8]))
		#expect(await loader.presentationBuilds == 0)

		let committedNinth = await overlay.quickPasteLazily(slot: 3)
		#expect(committedNinth?.id == ids[2])
		#expect(committed == [ids[2]])

		let selected = await overlay.commitSelectedLazily()
		#expect(selected?.id == ids[1])
		#expect(committed == [ids[2], ids[1]])
		#expect(overlay.loadedRegister(for: ids[2]) == nil)
		#expect(overlay.loadedRegister(for: ids[1]) == nil)

		let viaCard = await overlay.commitLazily(registerID: ids[0])
		#expect(viaCard?.id == ids[0])
		#expect(committed == [ids[2], ids[1], ids[0]])
		#expect(overlay.loadedRegister(for: ids[0]) == nil)
	}

	@Test func offscreenActionsLoadCompleteSnapshotsWithoutPresentation()
		async throws
	{
		let ids = (0..<9).map { _ in UUID() }
		var loaded: [UUID: LoadedRegister] = [:]
		for (index, id) in ids.enumerated() {
			loaded[id] = loadedRegister(id: id, text: "R\(index + 1)")
		}
		let complex = try complexRegister(id: ids[8])
		loaded[ids[8]] = RegisterCardPresentationBuilder.make(
			register: complex,
			missingReferences: []
		)
		let loader = FakeRegisterLoader(
			active: ids.map(summary),
			loaded: loaded
		)
		var committed: [RegisterSnapshot] = []
		let overlay = OverlayStore(loader: loader)
		overlay.onCommit = { committed.append($0) }
		overlay.markPresented()
		await overlay.waitForPendingSummaryLoad()
		for _ in 0..<3 {
			overlay.selectNext()
		}

		let selected = await overlay.commitSelectedLazily()
		let card = await overlay.commitLazily(registerID: ids[6])
		let pasted = await overlay.quickPasteLazily(slot: 9)

		#expect(selected?.id == ids[3])
		#expect(card?.id == ids[6])
		#expect(pasted == complex)
		#expect(committed.map(\.id) == [ids[3], ids[6], ids[8]])
		#expect(
			await loader.singleSnapshotRequests == [ids[3], ids[6], ids[8]]
		)
		#expect(await loader.healthChecks == [ids[3], ids[6], ids[8]])
		#expect(await loader.batchRequests.isEmpty)
		#expect(await loader.presentationBuilds == 0)
		#expect(overlay.loadedRegister(for: ids[3]) == nil)
		#expect(overlay.loadedRegister(for: ids[6]) == nil)
		#expect(overlay.loadedRegister(for: ids[8]) == nil)

		let full = try #require(await CommitPlanner.plan(for: complex))
		let plain = try #require(
			await CommitPlanner.plan(for: complex, plainTextOnly: true)
		)
		#expect(full.pasteboardSnapshot == complex.capturedSnapshot)
		#expect(
			full.pasteboardSnapshot.items.map(\.representations.count) == [
				2, 2,
			]
		)
		#expect(plain.pasteboardSnapshot == .plainText("first\nsecond"))
		#expect(complex.localPayload != nil)
		#expect(complex.localMetadataPayload != nil)
		#expect(!complex.isProjectionEligible)
	}
}
