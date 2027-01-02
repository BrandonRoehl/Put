import Foundation
import SwiftData
import Testing

@testable import Put

extension OverlayLazyLoadingTests {
	@Test func dismissingDuringOnDemandCommitLoadCancelsCommit() async throws {
		let id = UUID()
		var committed: [UUID] = []
		let gate = RegisterLoadGate()
		let loader = FakeRegisterLoader(
			active: [summary(id)],
			loaded: [id: loadedRegister(id: id, text: "A")],
			loadGates: [id: gate]
		)
		let overlay = OverlayStore(loader: loader)
		overlay.onCommit = { committed.append($0.id) }
		overlay.markPresented()
		await overlay.waitForPendingSummaryLoad()

		let commitTask = Task {
			await overlay.commitLazily(registerID: id)
		}
		await gate.waitUntilHeld()
		overlay.markDismissed()
		await gate.release()
		let result = await commitTask.value
		#expect(result == nil)
		#expect(committed.isEmpty)
	}

	@Test func dismissingDuringFileHealthCheckCancelsCommit() async throws {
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

		let commitTask = Task {
			await overlay.commitLazily(registerID: id)
		}
		await healthGate.waitUntilHeld()
		overlay.markDismissed()
		await healthGate.release()
		let result = await commitTask.value

		#expect(result == nil)
		#expect(committed.isEmpty)
	}

	@Test func selectionChangeDuringFileHealthCheckCancelsOldSelectedCommit()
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
	}

	@Test func newerSelectedCardAndQuickPasteActionsInvalidateOlderActions()
		async throws
	{
		let ids = (0..<3).map { _ in UUID() }
		let firstLoadGate = RegisterLoadGate()
		let secondLoadGate = RegisterLoadGate()
		var committed: [UUID] = []
		let loader = FakeRegisterLoader(
			active: ids.map(summary),
			loaded: Dictionary(
				uniqueKeysWithValues: ids.enumerated().map { index, id in
					(id, loadedRegister(id: id, text: "R\(index + 1)"))
				}
			),
			loadGates: [ids[0]: firstLoadGate, ids[1]: secondLoadGate]
		)
		let overlay = OverlayStore(loader: loader)
		overlay.onCommit = { committed.append($0.id) }
		overlay.markPresented()
		await overlay.waitForPendingSummaryLoad()

		let selectedTask = Task {
			await overlay.commitSelectedLazily()
		}
		await firstLoadGate.waitUntilHeld()
		let cardTask = Task {
			await overlay.commitLazily(registerID: ids[1])
		}
		await secondLoadGate.waitUntilHeld()
		let quickPasteResult = await overlay.quickPasteLazily(slot: 3)

		await firstLoadGate.release()
		let selectedResult = await selectedTask.value
		await secondLoadGate.release()
		let cardResult = await cardTask.value

		#expect(quickPasteResult?.id == ids[2])
		#expect(selectedResult == nil)
		#expect(cardResult == nil)
		#expect(committed == [ids[2]])
	}

	@Test func selectionChangeDuringLoadCancelsOldSelectedCommit() async throws
	{
		let (oldID, newID) = (UUID(), UUID())
		var committed: [UUID] = []
		let loadGate = RegisterLoadGate()
		let loader = FakeRegisterLoader(
			active: [summary(oldID), summary(newID)],
			loaded: [
				oldID: loadedRegister(id: oldID, text: "Old"),
				newID: loadedRegister(id: newID, text: "New"),
			],
			loadGates: [oldID: loadGate]
		)
		let overlay = OverlayStore(loader: loader)
		overlay.onCommit = { committed.append($0.id) }
		overlay.markPresented()
		await overlay.waitForPendingSummaryLoad()

		let commitTask = Task {
			await overlay.commitSelectedLazily()
		}
		await loadGate.waitUntilHeld()
		overlay.selectNext()
		await loadGate.release()
		let result = await commitTask.value

		#expect(result == nil)
		#expect(committed.isEmpty)
		#expect(overlay.selectedRegisterID == newID)
	}

	@Test func targetHiddenDuringFileHealthCheckCancelsCommit() async throws {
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
	}
}
