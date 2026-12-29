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

    var isSupported: Bool
    var isEnabled: Bool
    var isAccessibilityGranted: Bool

    init(isSupported: Bool, isEnabled: Bool, isAccessibilityGranted: Bool) {
        self.isSupported = isSupported
        self.isEnabled = isEnabled
        self.isAccessibilityGranted = isAccessibilityGranted
    }

    init(status: DirectPasteStatus) {
        self.init(
            isSupported: status.isSupported,
            isEnabled: status.isEnabled,
            isAccessibilityGranted: status.isAccessibilityGranted
        )
    }

    var status: DirectPasteStatus {
        DirectPasteStatus(
            isSupported: isSupported,
            isEnabled: isEnabled,
            isAccessibilityGranted: isAccessibilityGranted
        )
    }

    var isRowDisabled: Bool {
        !isSupported
    }

    var canToggle: Bool {
        isSupported
    }

    var needsAccessibilityPermission: Bool {
        isSupported && isEnabled && !isAccessibilityGranted
    }

    var accessibilityStatusText: String? {
        needsAccessibilityPermission ? Self.accessibilityNeededText : nil
    }

    var openSystemSettingsButtonTitle: String? {
        needsAccessibilityPermission ? Self.openSystemSettingsTitle : nil
    }
}
