import AppKit
import Foundation

/// Pure classification of macOS general-pasteboard privacy state.
enum PasteboardAccessStatus: String, CaseIterable, Equatable, Sendable {
    case allowed
    case notRequestedYet
    case asksEachTime
    case denied

    @available(macOS 15.4, *)
    init(accessBehavior: NSPasteboard.AccessBehavior) {
        switch accessBehavior {
        case .alwaysAllow:
            self = .allowed
        case .`default`:
            self = .notRequestedYet
        case .ask:
            self = .asksEachTime
        case .alwaysDeny:
            self = .denied
        @unknown default:
            self = .denied
        }
    }

    var displayLabel: String {
        switch self {
        case .allowed:
            "Allowed"
        case .notRequestedYet:
            "Not requested yet"
        case .asksEachTime:
            "Asks each time"
        case .denied:
            "Denied"
        }
    }

    /// `.ask`/`.alwaysDeny` pause background capture and show the overlay banner.
    var isRestricted: Bool {
        self == .asksEachTime || self == .denied
    }

    /// `.default` may naturally trigger the first system prompt on the first background read.
    var allowsBackgroundCapture: Bool {
        !isRestricted
    }

    /// `.default` apps have never prompted and are not listed in System Settings.
    var isListedInSystemSettings: Bool {
        self != .notRequestedYet
    }

    /// Only restricted states offer the Open System Settings shortcut.
    var isOpenSystemSettingsAvailable: Bool {
        isRestricted
    }
}

/// Settings/status data for the General Privacy row (#10).
struct PasteboardAccessSettings: Equatable, Sendable {
    static let title = "Pasteboard access"
    static let openSystemSettingsTitle = "Open System Settings…"
    static let systemSettingsURL = URL(
        string:
            "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension"
            + "?Privacy_Pasteboard"
    )!
    static let legacySystemSettingsURL = URL(
        string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Pasteboard"
    )!

    var status: PasteboardAccessStatus

    var displayLabel: String {
        status.displayLabel
    }

    var statusLabel: String {
        status.displayLabel
    }

    var isRestricted: Bool {
        status.isRestricted
    }

    var isOpenSystemSettingsAvailable: Bool {
        status.isOpenSystemSettingsAvailable
    }

    var openSystemSettingsButtonTitle: String? {
        isOpenSystemSettingsAvailable ? Self.openSystemSettingsTitle : nil
    }

    var showsPrivacyBanner: Bool {
        status.isRestricted
    }
}

/// Pure presentation model for the slim overlay banner.
struct PasteboardAccessBanner: Equatable, Sendable {
    static let message =
        "Put can't read the clipboard. Allow Pasteboard access in System Settings."
    static let openSystemSettingsTitle = "Open System Settings"

    var status: PasteboardAccessStatus

    var isVisible: Bool {
        status.isRestricted
    }

    var showsOpenSystemSettings: Bool {
        status.isOpenSystemSettingsAvailable
    }

    var openButtonTitle: String {
        Self.openSystemSettingsTitle
    }
}
