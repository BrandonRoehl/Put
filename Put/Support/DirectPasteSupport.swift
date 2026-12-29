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
