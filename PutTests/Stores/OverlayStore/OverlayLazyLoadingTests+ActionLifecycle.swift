import Foundation
import SwiftData
import Testing

@testable import Put

extension OverlayLazyLoadingTests {
	@Test func dismissingCommitCallbackPreventsStaleActionFromCommitting()
		async throws
	{
		let (staleID, latestID) = (UUID(), UUID())
		var committed: [UUID] = []
		let healthGate = RegisterLoadGate()
		let loader = FakeRegisterLoader(
			active: [summary(staleID), summary(latestID)],
			loaded: [
				staleID: loadedRegister(id: staleID, text: "Stale"),
				latestID: loadedRegister(id: latestID, text: "Latest"),
			],
			healthGates: [staleID: healthGate]
		)
		let overlay = OverlayStore(loader: loader)
		overlay.onCommit = { [weak overlay] in
			committed.append($0.id)
			overlay?.markDismissed()
		}
		overlay.markPresented()
		await overlay.waitForPendingSummaryLoad()

		let staleTask = Task {
			await overlay.commitLazily(registerID: staleID)
		}
		await healthGate.waitUntilHeld()
		let latestResult = await overlay.quickPasteLazily(slot: 2)
		#expect(latestResult?.id == latestID)
		#expect(committed == [latestID])
		#expect(!overlay.isPresented)

		await healthGate.release()
		let staleResult = await staleTask.value
		#expect(staleResult == nil)
		#expect(committed == [latestID])
	}

	@Test func publicLazyActionsCommitThroughOwnedTasks() async throws {
		let ids = (0..<3).map { _ in UUID() }
		var committed: [UUID] = []
		let loader = FakeRegisterLoader(
			active: ids.map(summary),
			loaded: Dictionary(
				uniqueKeysWithValues: ids.enumerated().map { index, id in
					(id, loadedRegister(id: id, text: "R\(index + 1)"))
				}
			)
		)
		let overlay = OverlayStore(loader: loader)
		overlay.onCommit = { committed.append($0.id) }
		overlay.markPresented()
		await overlay.waitForPendingSummaryLoad()

		overlay.quickPaste(slot: 2)
		await overlay.waitForPendingRegisterAction()
		#expect(committed == [ids[1]])

		overlay.commit(registerID: ids[2])
		await overlay.waitForPendingRegisterAction()
		#expect(committed == [ids[1], ids[2]])

		overlay.commitSelected()
		await overlay.waitForPendingRegisterAction()
		#expect(committed == [ids[1], ids[2], ids[0]])
	}

	@Test func viewportEvictionDismissesPreviewForUnloadedRegister()
		async throws
	{
		let ids = (0..<5).map { _ in UUID() }
		let summaries = ids.map(summary)
		var loaded: [UUID: LoadedRegister] = [:]
		for (index, id) in ids.enumerated() {
			loaded[id] = loadedRegister(id: id, text: "R\(index)")
		}
		let loader = FakeRegisterLoader(active: summaries, loaded: loaded)
		let overlay = OverlayStore(loader: loader)
		overlay.markPresented()
		await overlay.waitForPendingSummaryLoad()

		await overlay.setVisibleRange(0..<2)
		#expect(overlay.loadedRegister(for: ids[0]) != nil)
		overlay.togglePreview()
		#expect(overlay.isPreviewPresented)

		await overlay.setVisibleRange(2..<4)
		#expect(overlay.loadedRegister(for: ids[0]) == nil)
		#expect(!overlay.isPreviewPresented)
	}

	@Test func lazyReloadDismissesPreview() async throws {
		let (a, b) = (UUID(), UUID())
		var loaded: [UUID: LoadedRegister] = [:]
		loaded[a] = loadedRegister(id: a, text: "A")
		loaded[b] = loadedRegister(id: b, text: "B")
		let loader = FakeRegisterLoader(
			active: [summary(a), summary(b)],
			loaded: loaded
		)
		let overlay = OverlayStore(loader: loader)
		overlay.markPresented()
		await overlay.waitForPendingSummaryLoad()
		await overlay.setVisibleRange(0..<2)
		overlay.togglePreview()
		#expect(overlay.isPreviewPresented)

		overlay.reloadRegisters()
		await overlay.waitForPendingSummaryLoad()
		#expect(!overlay.isPreviewPresented)
	}
}
