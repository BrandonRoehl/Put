import Foundation

/// Accessibility and enablement status for General → Enable Direct Paste (#10).
struct DirectPasteStatus: Equatable, Sendable {
    var isSupported: Bool
    var isEnabled: Bool
    var isAccessibilityGranted: Bool

    static let unsupported = DirectPasteStatus(
        isSupported: false,
        isEnabled: false,
        isAccessibilityGranted: false
    )

    var needsAccessibilityPermission: Bool {
        isSupported && isEnabled && !isAccessibilityGranted
    }

    var accessibilityStatusText: String? {
        needsAccessibilityPermission ? DirectPasteSettings.accessibilityNeededText : nil
    }

    var isRowDisabled: Bool {
        !isSupported
    }

    var canToggle: Bool {
        isSupported
    }
}

/// Settings copy, defaults, and status-derived UI data for the General tab (#10).
struct DirectPasteSettings: Equatable, Sendable {
    static let settingKey = "directPasteEnabled"
    static let defaultEnabled = true
    static let title = "Enable Direct Paste"
    static let subtitle = "Automatically insert Registers into the active application"
    static let accessibilityNeededText = "Accessibility permission needed"
    static let openSystemSettingsTitle = "Open System Settings…"
    static let accessibilitySettingsURL = URL(
        string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
    )!

    var status: DirectPasteStatus

    init(isSupported: Bool, isEnabled: Bool, isAccessibilityGranted: Bool) {
        self.status = DirectPasteStatus(
            isSupported: isSupported,
            isEnabled: isEnabled,
            isAccessibilityGranted: isAccessibilityGranted
        )
    }

    init(status: DirectPasteStatus) {
        self.status = status
    }

    var isSupported: Bool {
        status.isSupported
    }

    var isEnabled: Bool {
        status.isEnabled
    }

    var isAccessibilityGranted: Bool {
        status.isAccessibilityGranted
    }

    var isRowDisabled: Bool {
        status.isRowDisabled
    }

    var canToggle: Bool {
        status.canToggle
    }

    var needsAccessibilityPermission: Bool {
        status.needsAccessibilityPermission
    }

    var accessibilityStatusText: String? {
        status.accessibilityStatusText
    }

    var openSystemSettingsButtonTitle: String? {
        needsAccessibilityPermission ? Self.openSystemSettingsTitle : nil
    }
}
