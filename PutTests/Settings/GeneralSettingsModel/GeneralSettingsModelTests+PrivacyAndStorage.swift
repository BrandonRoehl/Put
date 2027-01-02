import AppKit
import Foundation
import Testing

@testable import Put

extension GeneralSettingsModelTests {
	@Test
	func privacyRowReflectsAccessControllerStatusAndOpensSettingsWhenAvailable()
		throws
	{
		let access = FakePasteboardAccessProvider(status: .notRequestedYet)
		let recorder = PasteboardSettingsOpenRecorder()
		let controller = PasteboardAccessController(
			provider: access,
			clock: YieldingClipboardClock(),
			openSystemSettings: { recorder.record() }
		)
		let store = try StorageFixtures.makeStore()
		let model = GeneralSettingsFixtures.makeModel(
			store: store,
			accessController: controller
		)
		#expect(
			model.pasteboardAccessSettings.statusLabel == "Not requested yet"
		)
		#expect(
			model.pasteboardAccessSettings.openSystemSettingsButtonTitle == nil
		)

		access.status = .asksEachTime
		#expect(controller.refresh())
		#expect(model.pasteboardAccessSettings.statusLabel == "Asks each time")
		#expect(
			model.pasteboardAccessSettings.openSystemSettingsButtonTitle
				== "Open System Settings…"
		)
		model.openPasteboardSystemSettings()
		#expect(recorder.callCount == 1)

		access.status = .denied
		#expect(controller.refresh())
		#expect(model.pasteboardAccessSettings.statusLabel == "Denied")
		model.openPasteboardSystemSettings()
		#expect(recorder.callCount == 2)

		access.status = .allowed
		#expect(controller.refresh())
		#expect(model.pasteboardAccessSettings.statusLabel == "Allowed")
		#expect(
			model.pasteboardAccessSettings.openSystemSettingsButtonTitle == nil
		)
		model.openPasteboardSystemSettings()
		#expect(recorder.callCount == 2)
	}

	@Test func storageModeModelSetsFutureOnlyCaptures() async throws {
		let root = try FileTestFixtures.makeTempDirectory()
		let firstFile = try FileTestFixtures.writeFile("first.txt", in: root)
		let secondFile = try FileTestFixtures.writeFile("second.txt", in: root)
		let harness = try FileCaptureHarness(readsStorageModeFromStore: true)
		let model = GeneralSettingsFixtures.makeModel(store: harness.store)
		#expect(model.fileStorageMode == .reference)

		let firstID = try #require(
			(await harness.copySnapshot(
				FileTestFixtures.snapshot(files: [firstFile])
			))?.registerID
		)
		model.setFileStorageMode(.storeCopies)
		#expect(try harness.store.fileStorageMode() == .storeCopies)
		let secondID = try #require(
			(await harness.copySnapshot(
				FileTestFixtures.snapshot(files: [secondFile]),
				at: CaptureTestSupport.baseTime.addingTimeInterval(1)
			))?.registerID
		)
		#expect(
			try harness.store.register(id: firstID)?.localMetadata?.storageMode
				== .reference
		)
		#expect(
			try harness.store.register(id: secondID)?.localMetadata?.storageMode
				== .storeCopies
		)
	}
}
