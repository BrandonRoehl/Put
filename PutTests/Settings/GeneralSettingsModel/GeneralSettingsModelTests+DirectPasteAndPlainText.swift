import AppKit
import Foundation
import Testing

@testable import Put

private enum SaveFailureForDirectPaste: Error {
	case failed
}

extension GeneralSettingsModelTests {
	@Test
	func directPasteWiringCoversSupportedUnsupportedAndAccessibilityStates()
		throws
	{
		let harness = try DirectPasteHarness()
		let model = GeneralSettingsFixtures.makeModel(
			store: harness.store,
			directPaste: harness.coordinator
		)
		#expect(harness.accessibility.isTrustedCalls == 0)
		#expect(harness.accessibility.promptCalls == 0)
		#expect(model.directPaste.isSupported)
		#expect(model.directPaste.isEnabled)
		#expect(!model.directPaste.isRowDisabled)
		#expect(model.directPaste.canToggle)

		model.refreshDirectPasteStatus()
		#expect(harness.accessibility.isTrustedCalls == 1)
		#expect(harness.accessibility.promptCalls == 0)
		#expect(
			model.directPaste.accessibilityStatusText
				== "Accessibility permission needed"
		)
		#expect(
			model.directPaste.openSystemSettingsButtonTitle
				== "Open System Settings…"
		)

		model.setDirectPasteEnabled(false)
		#expect(try !harness.store.directPasteEnabled())
		#expect(model.directPaste.accessibilityStatusText == nil)
		let checksAfterOff = harness.accessibility.isTrustedCalls
		model.refreshDirectPasteStatus()
		#expect(harness.accessibility.isTrustedCalls == checksAfterOff)
		model.openAccessibilitySystemSettings()
		#expect(harness.openSettingsCalls.callCount == 1)

		harness.accessibility.trusted = false
		harness.accessibility.promptResult = false
		model.setDirectPasteEnabled(true)
		#expect(try harness.store.directPasteEnabled())
		#expect(harness.accessibility.promptCalls == 1)
		#expect(
			model.directPaste.accessibilityStatusText
				== "Accessibility permission needed"
		)

		harness.accessibility.trusted = true
		model.refreshDirectPasteStatus()
		#expect(model.directPaste.accessibilityStatusText == nil)
		#expect(model.directPaste.openSystemSettingsButtonTitle == nil)

		let failing = try DirectPasteHarness()
		let failingModel = GeneralSettingsFixtures.makeModel(
			store: failing.store,
			directPaste: failing.coordinator
		)
		#expect(failingModel.directPaste.isEnabled)
		failing.store.injectedSaveFailure = SaveFailureForDirectPaste.failed
		failingModel.setDirectPasteEnabled(false)
		#expect(failingModel.directPaste.isEnabled)
		#expect(try failing.store.directPasteEnabled())
		#expect(failingModel.preferenceSaveFailure?.kind == .saveFailed)
		#expect(failing.accessibility.promptCalls == 0)
		failingModel.retryFailedPreferenceSave()
		#expect(!failingModel.directPaste.isEnabled)
		#expect(try !failing.store.directPasteEnabled())
		#expect(failingModel.preferenceSaveFailure == nil)
		failing.store.injectedSaveFailure = SaveFailureForDirectPaste.failed
		failingModel.setDirectPasteEnabled(true)
		#expect(!failingModel.directPaste.isEnabled)
		#expect(failing.accessibility.promptCalls == 0)
		failingModel.retryFailedPreferenceSave()
		#expect(failingModel.directPaste.isEnabled)
		#expect(failing.accessibility.promptCalls == 1)

		let unsupported = try DirectPasteHarness(isSupported: false)
		let unsupportedModel = GeneralSettingsFixtures.makeModel(
			store: unsupported.store,
			directPaste: unsupported.coordinator
		)
		#expect(unsupportedModel.directPaste.isRowDisabled)
		#expect(!unsupportedModel.directPaste.canToggle)
		#expect(!unsupportedModel.directPaste.isSupported)
		#expect(unsupportedModel.directPaste.accessibilityStatusText == nil)
		unsupportedModel.setDirectPasteEnabled(true)
		unsupportedModel.refreshDirectPasteStatus()
		unsupportedModel.openAccessibilitySystemSettings()
		#expect(unsupported.accessibility.isTrustedCalls == 0)
		#expect(unsupported.accessibility.promptCalls == 0)
		#expect(unsupported.openSettingsCalls.callCount == 0)
	}

	@Test func alwaysPastePlainTextPersistsAndChangesCommitPlanningLive()
		async throws
	{
		let store = try StorageFixtures.makeStore()
		try store.saveRegisterBin(
			.clipboardHistory(updatedAt: GeneralSettingsFixtures.base)
		)
		let snapshot = CaptureTestSupport.snapshot(
			text: "Hello",
			extraRepresentations: [
				PasteboardRepresentationSnapshot(
					type: PasteboardTypeName.rtf,
					data: Data("rtf".utf8)
				)
			]
		)
		let register = RegisterSnapshot(
			id: UUID(),
			registerBinID: RegisterBinIdentifiers.clipboardHistory,
			kind: .richText,
			text: "Hello",
			snapshotPayload: try JSONEncoder().encode(snapshot),
			isSyncEligible: true,
			captureTime: GeneralSettingsFixtures.base,
			entryTime: GeneralSettingsFixtures.base,
			updatedAt: GeneralSettingsFixtures.base
		)
		try store.saveRegister(register)
		let overlay = OverlayStore(loader: LocalRegisterLoader())
		let model = GeneralSettingsFixtures.makeModel(
			store: store,
			onAlwaysPastePlainTextChange: { overlay.alwaysPastePlainText = $0 }
		)
		let pasteboard = FakePasteboard()
		let executor = CommitExecutor(
			pasteboard: pasteboard,
			toastPresenter: FakeToastPresenter(),
			recordOwnWrite: { _ in }
		)
		var flags: NSEvent.ModifierFlags = []
		let controller = OverlayController(
			store: overlay,
			menuController: AppMenuController(),
			commitExecutor: executor,
			modifierFlagsProvider: { flags }
		)

		await controller.commit(register)?.value
		#expect(pasteboard.writtenSnapshots.last == snapshot)

		model.setAlwaysPastePlainText(true)
		#expect(try store.alwaysPastePlainText())
		#expect(overlay.alwaysPastePlainText)
		await controller.commit(register)?.value
		#expect(pasteboard.writtenSnapshots.last == .plainText("Hello"))

		model.setAlwaysPastePlainText(false)
		flags = .shift
		await controller.commit(register)?.value
		#expect(pasteboard.writtenSnapshots.last == .plainText("Hello"))

		flags = []
		await controller.commit(register)?.value
		#expect(pasteboard.writtenSnapshots.last == snapshot)
	}
}
