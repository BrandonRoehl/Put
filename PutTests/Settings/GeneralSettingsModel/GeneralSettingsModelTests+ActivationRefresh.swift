import AppKit
import Foundation
import Testing

@testable import Put

extension GeneralSettingsModelTests {
	@Test
	func refreshTracksDeniedGrantedAndRevokedWithoutPrompting() throws {
		let harness = try DirectPasteHarness()
		let model = GeneralSettingsFixtures.makeModel(
			store: harness.store,
			directPaste: harness.coordinator
		)
		harness.accessibility.trusted = false
		model.refreshDirectPasteStatus()
		#expect(model.directPaste.isEnabled)
		#expect(
			model.directPaste.accessibilityStatusText
				== DirectPasteSettings.accessibilityNeededText
		)
		#expect(
			model.directPaste.openSystemSettingsButtonTitle
				== DirectPasteSettings.openSystemSettingsTitle
		)
		#expect(harness.accessibility.isTrustedCalls == 1)

		harness.accessibility.trusted = true
		model.refreshDirectPasteStatus()
		#expect(model.directPaste.isEnabled)
		#expect(model.directPaste.accessibilityStatusText == nil)
		#expect(model.directPaste.openSystemSettingsButtonTitle == nil)
		#expect(harness.accessibility.isTrustedCalls == 2)

		harness.accessibility.trusted = false
		model.refreshDirectPasteStatus()
		#expect(model.directPaste.isEnabled)
		#expect(
			model.directPaste.accessibilityStatusText
				== DirectPasteSettings.accessibilityNeededText
		)
		#expect(
			model.directPaste.openSystemSettingsButtonTitle
				== DirectPasteSettings.openSystemSettingsTitle
		)
		#expect(harness.accessibility.isTrustedCalls == 3)
		#expect(harness.accessibility.promptCalls == 0)
		#expect(try harness.store.directPasteEnabled())
	}

	@Test
	func refreshSkipsTrustChecksWhenDisabledOrUnsupported() throws {
		let disabled = try DirectPasteHarness()
		try disabled.store.setDirectPasteEnabled(false)
		let disabledModel = GeneralSettingsFixtures.makeModel(
			store: disabled.store,
			directPaste: disabled.coordinator
		)
		disabledModel.refreshDirectPasteStatus()
		#expect(disabled.accessibility.isTrustedCalls == 0)
		#expect(disabled.accessibility.promptCalls == 0)
		#expect(disabledModel.directPaste.accessibilityStatusText == nil)
		#expect(disabledModel.directPaste.openSystemSettingsButtonTitle == nil)

		let unsupported = try DirectPasteHarness(isSupported: false)
		let unsupportedModel = GeneralSettingsFixtures.makeModel(
			store: unsupported.store,
			directPaste: unsupported.coordinator
		)
		unsupportedModel.refreshDirectPasteStatus()
		#expect(unsupported.accessibility.isTrustedCalls == 0)
		#expect(unsupported.accessibility.promptCalls == 0)
		#expect(unsupportedModel.directPaste.isRowDisabled)
		#expect(!unsupportedModel.directPaste.canToggle)
		#expect(unsupportedModel.directPaste.accessibilityStatusText == nil)
	}

	@Test
	func appActivationRefreshesGeneralDirectPasteStatusPassively() throws {
		let harness = try DirectPasteHarness()
		let model = GeneralSettingsFixtures.makeModel(
			store: harness.store,
			directPaste: harness.coordinator
		)
		#expect(
			model.directPaste.accessibilityStatusText
				== DirectPasteSettings.accessibilityNeededText
		)
		harness.accessibility.trusted = true
		let delegate = AppDelegate()
		delegate.generalSettingsModel = model

		delegate.applicationDidBecomeActive(
			Notification(
				name: NSApplication.didBecomeActiveNotification
			)
		)

		#expect(harness.accessibility.isTrustedCalls == 1)
		#expect(harness.accessibility.promptCalls == 0)
		#expect(model.directPaste.isEnabled)
		#expect(model.directPaste.accessibilityStatusText == nil)
		#expect(model.directPaste.openSystemSettingsButtonTitle == nil)
		#expect(try harness.store.directPasteEnabled())

		let disabled = try DirectPasteHarness()
		try disabled.store.setDirectPasteEnabled(false)
		delegate.generalSettingsModel = GeneralSettingsFixtures.makeModel(
			store: disabled.store,
			directPaste: disabled.coordinator
		)
		delegate.applicationDidBecomeActive(
			Notification(
				name: NSApplication.didBecomeActiveNotification
			)
		)
		#expect(disabled.accessibility.isTrustedCalls == 0)
		#expect(disabled.accessibility.promptCalls == 0)
	}
}
