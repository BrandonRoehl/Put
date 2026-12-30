import Foundation

/// Whether this build compiled in Direct Paste support.
enum DirectPasteSupport {
    static var isSupported: Bool {
        #if PUT_DIRECT_PASTE_SUPPORTED
            true
        #else
            false
        #endif
    }

    static let gate = DirectPasteGate(isSupported: isSupported)
}

/// Combined availability inputs used by commit planning and status display.
nonisolated struct DirectPasteAvailability: Equatable, Sendable {
    var isSupported: Bool
    var isEnabled: Bool
    var isAccessibilityGranted: Bool

    static let unavailable = DirectPasteAvailability(
        isSupported: false,
        isEnabled: false,
        isAccessibilityGranted: false
    )

    var allowsDirectPaste: Bool {
        isSupported && isEnabled && isAccessibilityGranted
    }
}

/// Shape of the synthesized paste keystroke in Direct Paste builds.
enum CommandVPasteSpec {
    static let virtualKeyCode: UInt16 = 9
    static let includesCommandModifier = true
    static let postsKeyDownAndKeyUp = true
}
