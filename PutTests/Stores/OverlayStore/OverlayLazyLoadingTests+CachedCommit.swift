import Foundation
import SwiftData
import Testing

@testable import Put

extension OverlayLazyLoadingTests {
	@Test
	func visibleLoadedCommitUsesCachedSnapshotWithoutFetchingAndRechecksHealth()
		async throws
	{
		let ids = (0..<2).map { _ in UUID() }
		let cached = loadedRegister(id: ids[0], text: "Cached")
		let loader = FakeRegisterLoader(
			active: ids.map(summary),
			loaded: [
				ids[0]: cached,
				ids[1]: loadedRegister(id: ids[1], text: "Second"),
			]
		)
		var committed: [RegisterSnapshot] = []
		let overlay = OverlayStore(loader: loader)
		overlay.onCommit = { committed.append($0) }
		overlay.markPresented()
		await overlay.waitForPendingSummaryLoad()
		await overlay.setVisibleRange(0..<2)

		#expect(await loader.batchRequests.count == 1)
		#expect(await loader.presentationBuilds == 2)

		await loader.updateLoaded(loadedRegister(id: ids[0], text: "Changed"))
		await loader.setHealth(false, for: ids[0])

		let blocked = await overlay.commitSelectedLazily()
		#expect(blocked == nil)
		#expect(committed.isEmpty)
		#expect(await loader.healthChecks == [ids[0]])
		#expect(await loader.singleSnapshotRequests.isEmpty)
		#expect(await loader.batchRequests.count == 1)
		#expect(await loader.presentationBuilds == 2)

		await loader.setHealth(true, for: ids[0])
		let submitted = await overlay.commitSelectedLazily()
		#expect(submitted == cached.snapshot)
		#expect(committed == [cached.snapshot])
		#expect(await loader.healthChecks == [ids[0], ids[0]])
		#expect(await loader.singleSnapshotRequests.isEmpty)
		#expect(await loader.batchRequests.count == 1)
		#expect(await loader.presentationBuilds == 2)
	}

	@Test func cachedCardAndQuickPasteCommitWithoutFetchingSnapshots()
		async throws
	{
		let ids = (0..<3).map { _ in UUID() }
		let second = loadedRegister(id: ids[1], text: "Second")
		let third = loadedRegister(id: ids[2], text: "Third")
		let loader = FakeRegisterLoader(
			active: ids.map(summary),
			loaded: [
				ids[0]: loadedRegister(id: ids[0], text: "First"),
				ids[1]: second,
				ids[2]: third,
			]
		)
		var committed: [UUID] = []
		let overlay = OverlayStore(loader: loader)
		overlay.onCommit = { committed.append($0.id) }
		overlay.markPresented()
		await overlay.waitForPendingSummaryLoad()
		await overlay.setVisibleRange(0..<3)

		let card = await overlay.commitLazily(registerID: ids[1])
		let pasted = await overlay.quickPasteLazily(slot: 3)

		#expect(card == second.snapshot)
		#expect(pasted == third.snapshot)
		#expect(committed == [ids[1], ids[2]])
		#expect(await loader.healthChecks == [ids[1], ids[2]])
		#expect(await loader.singleSnapshotRequests.isEmpty)
		#expect(await loader.batchRequests.count == 1)
		#expect(await loader.presentationBuilds == 3)
	}

	@Test func cachedCommitRevalidatesFreshHealthInsteadOfPresentation()
		async throws
	{
		let ids = (0..<2).map { _ in UUID() }
		let staleMissing = loadedRegister(
			id: ids[0],
			text: "Presented missing",
			missingReferences: [
				MissingFileReference(index: 0, displayName: "gone.txt")
			]
		)
		let staleHealthy = loadedRegister(id: ids[1], text: "Presented healthy")
		let loader = FakeRegisterLoader(
			active: ids.map(summary),
			loaded: [
				ids[0]: staleMissing,
				ids[1]: staleHealthy,
			],
			healthResults: [
				ids[0]: true,
				ids[1]: false,
			]
		)
		var committed: [UUID] = []
		let overlay = OverlayStore(loader: loader)
		overlay.onCommit = { committed.append($0.id) }
		overlay.markPresented()
		await overlay.waitForPendingSummaryLoad()
		await overlay.setVisibleRange(0..<2)

		#expect(
			overlay.missingReferences(for: ids[0]).map(\.displayName) == [
				"gone.txt"
			]
		)
		#expect(overlay.missingReferences(for: ids[1]).isEmpty)

		let first = await overlay.commitSelectedLazily()
		#expect(first?.id == ids[0])
		overlay.selectNext()
		let second = await overlay.commitSelectedLazily()
		#expect(second == nil)
		#expect(committed == [ids[0]])
		#expect(await loader.healthChecks == [ids[0], ids[1]])
		#expect(await loader.singleSnapshotRequests.isEmpty)
		#expect(await loader.presentationBuilds == 2)
	}

	@Test func dismissingDuringCachedHealthCheckCancelsCommit() async throws {
		let id = UUID()
		var committed: [UUID] = []
		let healthGate = RegisterLoadGate()
		let loader = FakeRegisterLoader(
			active: [summary(id)],
			loaded: [id: loadedRegister(id: id, text: "A")],
			healthGates: [id: healthGate]
		)
		let overlay = OverlayStore(loader: loader)
		overlay.onCommit = { committed.append($0.id) }
		overlay.markPresented()
		await overlay.waitForPendingSummaryLoad()
		await overlay.setVisibleRange(0..<1)

		let commitTask = Task {
			await overlay.commitSelectedLazily()
		}
		await healthGate.waitUntilHeld()
		overlay.markDismissed()
		await healthGate.release()
		let result = await commitTask.value

		#expect(result == nil)
		#expect(committed.isEmpty)
		#expect(await loader.singleSnapshotRequests.isEmpty)
		#expect(await loader.healthChecks == [id])
		#expect(await loader.presentationBuilds == 1)
	}
}
