import Foundation
import Testing

@testable import Put

@MainActor
struct DirectPasteToggleTests {
    @Test func togglingOffStopsAccessibilityChecksAndTogglingOnRequestsImmediately() async throws {
        let harness = try DirectPasteHarness()
        harness.accessibility.trusted = true

        try harness.coordinator.setEnabled(false)
        #expect(try !harness.store.directPasteEnabled())
        #expect(harness.accessibility.isTrustedCalls == 0)
        #expect(harness.accessibility.promptCalls == 0)

        let status = harness.coordinator.status()
        #expect(status.isSupported)
        #expect(!status.isEnabled)
        #expect(!status.isAccessibilityGranted)
        #expect(status.accessibilityStatusText == nil)
        #expect(harness.accessibility.isTrustedCalls == 0)

        let register = try DirectPasteFixture.register()
        _ = await harness.commit(register)?.value
        #expect(harness.accessibility.isTrustedCalls == 0)
        #expect(harness.accessibility.promptCalls == 0)
        #expect(harness.poster.postCount == 0)
        #expect(harness.presenter.specs == [.copyOnly])
        #expect(harness.pasteboard.writtenSnapshots == [.plainText("Clip")])
        #expect(harness.previousApp.activateCalls == 1)

        harness.accessibility.trusted = false
        harness.accessibility.promptResult = false
        try harness.coordinator.setEnabled(true)
        #expect(try harness.store.directPasteEnabled())
        #expect(harness.accessibility.promptCalls == 1)
        #expect(harness.accessibility.isTrustedCalls == 0)

        let settings = harness.coordinator.settings()
        #expect(settings.isSupported)
        #expect(settings.isEnabled)
        #expect(!settings.isAccessibilityGranted)
        #expect(settings.accessibilityStatusText == "Accessibility permission needed")
        #expect(settings.openSystemSettingsButtonTitle == "Open System Settings…")
        #expect(harness.accessibility.isTrustedCalls == 1)

        harness.coordinator.openSystemSettings()
        #expect(harness.openSettingsCalls.callCount == 1)
    }

    @Test func disabledButTrustedStillUsesCopyOnly() async throws {
        let harness = try DirectPasteHarness()
        harness.accessibility.trusted = true
        try harness.coordinator.setEnabled(false)
        let callsBefore = harness.accessibility.isTrustedCalls

        let register = try DirectPasteFixture.register()
        _ = await harness.commit(register)?.value

        #expect(harness.accessibility.isTrustedCalls == callsBefore)
        #expect(harness.poster.postCount == 0)
        #expect(harness.presenter.specs == [.copyOnly])
    }

    @Test func unsupportedBuildNeverChecksAccessibilityOrPersistsToggle() async throws {
        let harness = try DirectPasteHarness(isSupported: false)
        #expect(harness.accessibility.isTrustedCalls == 0)
        #expect(harness.accessibility.promptCalls == 0)

        let status = harness.coordinator.status()
        #expect(status == .unsupported)
        #expect((try harness.store.directPasteEnabled()) == true)

        let settings = harness.coordinator.settings()
        #expect(settings.isRowDisabled)
        #expect(!settings.isSupported)
        #expect(settings.accessibilityStatusText == nil)
        #expect(!settings.canToggle)

        try harness.coordinator.setEnabled(true)
        try harness.coordinator.setEnabled(false)
        harness.coordinator.openSystemSettings()
        #expect(harness.accessibility.isTrustedCalls == 0)
        #expect(harness.accessibility.promptCalls == 0)
        #expect(harness.openSettingsCalls.callCount == 0)
        #expect(try harness.store.directPasteEnabled())

        let register = try DirectPasteFixture.register()
        _ = await harness.commit(register)?.value
        #expect(harness.accessibility.isTrustedCalls == 0)
        #expect(harness.accessibility.promptCalls == 0)
        #expect(harness.poster.postCount == 0)
        #expect(harness.presenter.specs == [.copyOnly])
        #expect(harness.pasteboard.writtenSnapshots == [.plainText("Clip")])
        #expect(harness.dismissed)
    }

    @Test func statusReflectsGrantedAndUnsupportedStatesWithoutPrompting() throws {
        let harness = try DirectPasteHarness()
        harness.accessibility.trusted = false
        let denied = harness.coordinator.status()
        #expect(denied.isSupported)
        #expect(denied.isEnabled)
        #expect(!denied.isAccessibilityGranted)
        #expect(denied.accessibilityStatusText == "Accessibility permission needed")
        #expect(harness.accessibility.promptCalls == 0)

        harness.accessibility.trusted = true
        let granted = harness.coordinator.status()
        #expect(granted.isAccessibilityGranted)
        #expect(granted.accessibilityStatusText == nil)
        #expect(harness.accessibility.promptCalls == 0)

        try harness.coordinator.setEnabled(false)
        harness.accessibility.trusted = true
        let checksBefore = harness.accessibility.isTrustedCalls
        _ = harness.coordinator.status()
        #expect(harness.accessibility.isTrustedCalls == checksBefore)
    }
}
