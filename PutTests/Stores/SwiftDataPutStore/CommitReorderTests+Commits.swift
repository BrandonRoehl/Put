import Foundation
import Testing

@testable import Put

extension CommitReorderTests {
	@Test func directPasteCommitRefreshesEntryTimeAndOrder() async throws {
		let store = try StorageFixtures.makeStore()
		try store.saveRegisterBin(.clipboardHistory(updatedAt: base))
		let oldest = try seed(
			store,
			boardID: RegisterBinIdentifiers.clipboardHistory,
			text: "Oldest",
			offset: 0
		)
		_ = try seed(
			store,
			boardID: RegisterBinIdentifiers.clipboardHistory,
			text: "Newest",
			offset: 1
		)
		let harness = try DirectPasteHarness(store: store)
		harness.accessibility.trusted = true
		harness.previousApp.frontmost = true
		let commitTime = base.addingTimeInterval(100)
		let overlay = OverlayStore(
			store: store,
			loader: SwiftDataRegisterLoader(container: store.container)
		)

		let task = harness.coordinator.commit(
			oldest,
			plainTextOnly: false,
			fileReferences: nil,
			previousApp: PreviousAppTarget(harness.previousApp),
			beforeCompletion: {
				overlay.recordCommit(registerID: oldest.id, at: commitTime)
			}
		)
		await task.value

		#expect(harness.poster.postCount == 1)
		let registers = try store.clipboardHistoryRegisters()
		#expect(registers.map(\.text) == ["Oldest", "Newest"])
		#expect(registers.first?.id == oldest.id)
		#expect(registers.first?.captureTime == oldest.captureTime)
		#expect(registers.first?.entryTime == commitTime)
		#expect(registers.first?.updatedAt == commitTime)
	}

	@Test func quickPasteCommitRefreshesEntryTimeAndOrder() async throws {
		let store = try StorageFixtures.makeStore()
		try store.saveRegisterBin(.clipboardHistory(updatedAt: base))
		let oldest = try seed(
			store,
			boardID: RegisterBinIdentifiers.clipboardHistory,
			text: "Oldest",
			offset: 0
		)
		_ = try seed(
			store,
			boardID: RegisterBinIdentifiers.clipboardHistory,
			text: "Newest",
			offset: 1
		)

		let pasteboard = FakePasteboard()
		let executor = CommitExecutor(
			pasteboard: pasteboard,
			toastPresenter: FakeToastPresenter(),
			recordOwnWrite: { _ in }
		)
		let overlay = OverlayStore(
			store: store,
			loader: SwiftDataRegisterLoader(container: store.container)
		)
		let controller = OverlayController(
			store: overlay,
			menuController: AppMenuController(),
			commitExecutor: executor
		)
		overlay.onCommit = { controller.commit($0) }
		await overlay.presentForTesting()

		controller.handleQuickPaste(slot: 2)
		await overlay.waitForPendingRegisterAction()
		await controller.waitForPendingCommit()

		#expect(pasteboard.writtenSnapshots == [.plainText("Oldest")])
		let registers = try store.clipboardHistoryRegisters()
		#expect(registers.map(\.text) == ["Oldest", "Newest"])
		#expect(registers.first?.id == oldest.id)
		#expect(registers.first?.captureTime == oldest.captureTime)
		#expect(registers.first?.entryTime != oldest.entryTime)
	}

	@Test func lazyCommitRefreshesEntryTimeAndOrder() async throws {
		let store = try StorageFixtures.makeStore()
		try store.saveRegisterBin(.clipboardHistory(updatedAt: base))
		let oldest = try seed(
			store,
			boardID: RegisterBinIdentifiers.clipboardHistory,
			text: "Oldest",
			offset: 0
		)
		_ = try seed(
			store,
			boardID: RegisterBinIdentifiers.clipboardHistory,
			text: "Newest",
			offset: 1
		)

		let pasteboard = FakePasteboard()
		let executor = CommitExecutor(
			pasteboard: pasteboard,
			toastPresenter: FakeToastPresenter(),
			recordOwnWrite: { _ in }
		)
		let loader = SwiftDataRegisterLoader(container: store.container)
		let overlay = OverlayStore(store: store, loader: loader)
		let controller = OverlayController(
			store: overlay,
			menuController: AppMenuController(),
			commitExecutor: executor
		)
		overlay.onCommit = { controller.commit($0) }
		overlay.markPresented()
		await overlay.waitForPendingSummaryLoad()
		overlay.selectNext()

		let committed = await overlay.commitSelectedLazily()
		await controller.waitForPendingCommit()

		#expect(committed?.id == oldest.id)
		#expect(pasteboard.writtenSnapshots == [.plainText("Oldest")])
		let registers = try store.clipboardHistoryRegisters()
		#expect(registers.map(\.text) == ["Oldest", "Newest"])
		#expect(registers.first?.id == oldest.id)
		#expect(registers.first?.captureTime == oldest.captureTime)
		#expect(registers.first?.entryTime != oldest.entryTime)
	}

	@Test func commitMovesRegisterToFrontOfItsRegisterBin() async throws {
		let store = try StorageFixtures.makeStore()
		try store.saveRegisterBin(.clipboardHistory(updatedAt: base))
		let oldest = try seed(
			store,
			boardID: RegisterBinIdentifiers.clipboardHistory,
			text: "Oldest",
			offset: 0
		)
		_ = try seed(
			store,
			boardID: RegisterBinIdentifiers.clipboardHistory,
			text: "Middle",
			offset: 1
		)
		_ = try seed(
			store,
			boardID: RegisterBinIdentifiers.clipboardHistory,
			text: "Newest",
			offset: 2
		)

		let pasteboard = FakePasteboard()
		let executor = CommitExecutor(
			pasteboard: pasteboard,
			toastPresenter: FakeToastPresenter(),
			recordOwnWrite: { _ in }
		)
		let overlayStore = OverlayStore(
			store: store,
			loader: SwiftDataRegisterLoader(container: store.container)
		)
		let controller = OverlayController(
			store: overlayStore,
			menuController: AppMenuController(),
			commitExecutor: executor
		)

		await controller.commit(oldest)?.value

		#expect(pasteboard.writtenSnapshots == [.plainText("Oldest")])
		let registers = try store.clipboardHistoryRegisters()
		#expect(registers.map(\.text) == ["Oldest", "Newest", "Middle"])
		#expect(registers.first?.id == oldest.id)
		#expect(registers.first?.captureTime == oldest.captureTime)
		#expect(registers.first?.entryTime != oldest.entryTime)
	}
}
