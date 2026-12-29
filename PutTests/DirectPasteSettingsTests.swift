import Foundation
import Testing

@testable import Put

@MainActor
struct DirectPasteSettingsTests {
    @Test func directPasteSettingsForwardsToSingleStatusValue() {
        let status = DirectPasteStatus(
            isSupported: true,
            isEnabled: true,
            isAccessibilityGranted: false
        )
        var settings = DirectPasteSettings(status: status)
        #expect(settings.status == status)
        #expect(settings.isSupported)
        #expect(settings.isEnabled)
        #expect(!settings.isAccessibilityGranted)
        #expect(settings.needsAccessibilityPermission)
        #expect(settings.accessibilityStatusText == DirectPasteSettings.accessibilityNeededText)
        #expect(settings.openSystemSettingsButtonTitle == DirectPasteSettings.openSystemSettingsTitle)

        settings.status.isAccessibilityGranted = true
        #expect(!settings.needsAccessibilityPermission)
        #expect(settings.accessibilityStatusText == nil)
        #expect(settings.openSystemSettingsButtonTitle == nil)
    }

    @Test func statusOwnsRowDerivedBooleans() {
        let supported = DirectPasteStatus(
            isSupported: true,
            isEnabled: false,
            isAccessibilityGranted: false
        )
        #expect(supported.canToggle)
        #expect(!supported.isRowDisabled)
        #expect(!DirectPasteStatus.unsupported.canToggle)
        #expect(DirectPasteStatus.unsupported.isRowDisabled)
    }
}
