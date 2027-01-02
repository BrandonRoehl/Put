import AppKit
import Carbon
import Foundation
import Testing

@testable import Put

extension QuickPasteTests {
	@Test func quickPasteSlotsRenumberOverFilteredListAndOutOfRangeNoOps()
		async throws
	{
		let newest = textRegister("Alpha One", at: 10)
		let beta = textRegister("Beta", at: 9)
		let oldest = textRegister("Alphabet", at: 8)
		let loader = LocalRegisterLoader(registers: [newest, beta, oldest])

		var committed: [UUID] = []
		let overlay = OverlayStore(loader: loader) { committed.append($0.id) }
		await overlay.presentForTesting()
		await overlay.updateSearchForTesting("alpha")

		#expect(overlay.visibleRegisters.map(\.id) == [newest.id, oldest.id])
		#expect(overlay.visibleRegister(atQuickPasteSlot: 1)?.id == newest.id)
		#expect(overlay.visibleRegister(atQuickPasteSlot: 2)?.id == oldest.id)
		#expect(overlay.visibleRegister(atQuickPasteSlot: 3) == nil)
		#expect(overlay.visibleRegister(atQuickPasteSlot: 0) == nil)
		#expect(overlay.visibleRegister(atQuickPasteSlot: 10) == nil)

		#expect(await overlay.quickPasteLazily(slot: 2)?.id == oldest.id)
		#expect(committed == [oldest.id])
		#expect(await overlay.quickPasteLazily(slot: 3) == nil)
		#expect(await overlay.quickPasteLazily(slot: 0) == nil)
		#expect(await overlay.quickPasteLazily(slot: 10) == nil)
		#expect(committed == [oldest.id])

		await overlay.updateSearchForTesting("missing")
		#expect(await overlay.quickPasteLazily(slot: 1) == nil)
		#expect(committed == [oldest.id])
	}

	@Test func quickPasteCommitsVisibleRichCardWithPlainTextModifier()
		async throws
	{
		let store = try makeStore()
		let richSnapshot = PasteboardSnapshot(items: [
			PasteboardItemSnapshot(representations: [
				PasteboardRepresentationSnapshot(
					type: PasteboardTypeName.rtf,
					data: Data("rtf".utf8)
				),
				PasteboardRepresentationSnapshot(
					type: PasteboardTypeName.utf8PlainText,
					data: Data("Hello rich".utf8)
				),
			])
		])
		let rich = RegisterSnapshot(
			id: UUID(),
			registerBinID: historyID,
			kind: .richText,
			text: "Hello rich",
			snapshotPayload: try JSONEncoder().encode(richSnapshot),
			isSyncEligible: true,
			captureTime: base,
			entryTime: base,
			updatedAt: base
		)
		try store.saveRegister(rich)

		var flags: NSEvent.ModifierFlags = [.command]
		let pasteboard = FakePasteboard()
		let overlay = makeOverlay(store: store)
		let controller = makeController(
			store: overlay,
			flags: { flags },
			pasteboard: pasteboard
		)
		overlay.onCommit = { controller.commit($0) }
		await overlay.presentForTesting()
		await overlay.updateSearchForTesting("hello")
		controller.handleQuickPaste(slot: 1)
		await overlay.waitForPendingRegisterAction()
		await controller.waitForPendingCommit()
		#expect(pasteboard.writtenSnapshots.last == richSnapshot)

		await overlay.presentForTesting()
		await overlay.updateSearchForTesting("hello")
		flags = [.command, .shift]
		controller.handleQuickPaste(slot: 1)
		await overlay.waitForPendingRegisterAction()
		await controller.waitForPendingCommit()
		#expect(pasteboard.writtenSnapshots.last == .plainText("Hello rich"))

		await overlay.presentForTesting()
		await overlay.updateSearchForTesting("hello")
		#expect(!overlay.alwaysPastePlainText)
		overlay.alwaysPastePlainText = true
		flags = [.command]
		controller.handleQuickPaste(slot: 1)
		await overlay.waitForPendingRegisterAction()
		await controller.waitForPendingCommit()
		#expect(pasteboard.writtenSnapshots.last == .plainText("Hello rich"))
	}

	@Test func quickPasteBlocksMissingReferences() async throws {
		let root = try FileTestFixtures.makeTempDirectory()
		let file = try FileTestFixtures.writeFile("doc.txt", in: root)
		let harness = try FileCaptureHarness(storageMode: .reference)
		let registerID = try #require(
			(await harness.copySnapshot(
				FileTestFixtures.snapshot(files: [file])
			))?.registerID
		)
		try FileManager.default.removeItem(at: file)

		var committed: [UUID] = []
		let overlay = OverlayStore(
			store: harness.store,
			fileReferences: harness.fileReferences,
			loader: SwiftDataRegisterLoader(
				container: (harness.store as! SwiftDataPutStore).container,
				fileReferences: harness.fileReferences
			)
		)
		overlay.onCommit = { committed.append($0.id) }
		await overlay.presentForTesting()
		#expect(await overlay.quickPasteLazily(slot: 1) == nil)
		overlay.quickPaste(slot: 1)
		await overlay.waitForPendingRegisterAction()
		#expect(committed.isEmpty)
		#expect(overlay.registers.first?.id == registerID)
	}
}
