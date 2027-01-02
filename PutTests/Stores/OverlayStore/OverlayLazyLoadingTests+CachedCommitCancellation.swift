import Foundation
import SwiftData
import Testing

@testable import Put

extension OverlayLazyLoadingTests {
	@Test func newerCachedActionInvalidatesOlderCachedActionDuringHealthCheck()
		async throws
	{
		let ids = (0..<2).map { _ in UUID() }
		var committed: [UUID] = []
		let healthGate = RegisterLoadGate()
		let loader = FakeRegisterLoader(
			active: ids.map(summary),
			loaded: [
				ids[0]: loadedRegister(id: ids[0], text: "Old"),
				ids[1]: loadedRegister(id: ids[1], text: "New"),
			],
			healthGates: [ids[0]: healthGate]
		)
		let overlay = OverlayStore(loader: loader)
		overlay.onCommit = { committed.append($0.id) }
		overlay.markPresented()
		await overlay.waitForPendingSummaryLoad()
		await overlay.setVisibleRange(0..<2)

		let selectedTask = Task {
			await overlay.commitSelectedLazily()
		}
		await healthGate.waitUntilHeld()
		let cardResult = await overlay.commitLazily(registerID: ids[1])
		await healthGate.release()
		let selectedResult = await selectedTask.value

		#expect(cardResult?.id == ids[1])
		#expect(selectedResult == nil)
		#expect(committed == [ids[1]])
		#expect(await loader.singleSnapshotRequests.isEmpty)
		#expect(await loader.healthChecks == [ids[0], ids[1]])
		#expect(await loader.presentationBuilds == 2)
	}

	@Test func selectionChangeDuringCachedHealthCheckCancelsOldSelectedCommit()
		async throws
	{
		let (oldID, newID) = (UUID(), UUID())
		var committed: [UUID] = []
		let healthGate = RegisterLoadGate()
		let loader = FakeRegisterLoader(
			active: [summary(oldID), summary(newID)],
			loaded: [
				oldID: loadedRegister(id: oldID, text: "Old"),
				newID: loadedRegister(id: newID, text: "New"),
			],
			healthGates: [oldID: healthGate]
		)
		let overlay = OverlayStore(loader: loader)
		overlay.onCommit = { committed.append($0.id) }
		overlay.markPresented()
		await overlay.waitForPendingSummaryLoad()
		await overlay.setVisibleRange(0..<2)

		let commitTask = Task {
			await overlay.commitSelectedLazily()
		}
		await healthGate.waitUntilHeld()
		overlay.selectNext()
		await healthGate.release()
		let result = await commitTask.value

		#expect(result == nil)
		#expect(committed.isEmpty)
		#expect(overlay.selectedRegisterID == newID)
		#expect(await loader.singleSnapshotRequests.isEmpty)
		#expect(await loader.presentationBuilds == 2)
	}

	@Test func cachedTargetHiddenDuringHealthCheckCancelsCommit() async throws {
		let id = UUID()
		var committed: [UUID] = []
		let healthGate = RegisterLoadGate()
		let loader = FakeRegisterLoader(
			active: [summary(id)],
			searchResults: ["empty": []],
			loaded: [id: loadedRegister(id: id, text: "A")],
			healthGates: [id: healthGate]
		)
		let overlay = OverlayStore(loader: loader)
		overlay.onCommit = { committed.append($0.id) }
		overlay.markPresented()
		await overlay.waitForPendingSummaryLoad()
		await overlay.setVisibleRange(0..<1)

		let commitTask = Task {
			await overlay.commitLazily(registerID: id)
		}
		await healthGate.waitUntilHeld()
		overlay.searchQuery = "empty"
		await overlay.waitForPendingSummaryLoad()
		await healthGate.release()
		let result = await commitTask.value

		#expect(result == nil)
		#expect(committed.isEmpty)
		#expect(overlay.visibleRegisterSummaries.isEmpty)
		#expect(await loader.singleSnapshotRequests.isEmpty)
	}
}
