import Foundation

#if PUT_DIRECT_PASTE_SUPPORTED
    import ApplicationServices
    import CoreGraphics

    /// Accessibility and synthesized-paste access compiled only into Direct Paste builds.
    enum DirectPasteAccess {
        static var isAccessibilityTrusted: Bool {
            AXIsProcessTrusted()
        }

        @discardableResult
        static func requestAccessibilityPrompt() -> Bool {
            let options =
                [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
            return AXIsProcessTrustedWithOptions(options)
        }

        /// Posts a single Command-V key down/up pair to the system HID event tap.
        @discardableResult
        static func postCommandV() -> Bool {
            guard let source = CGEventSource(stateID: .hidSystemState),
                let keyDown = CGEvent(
                    keyboardEventSource: source,
                    virtualKey: CGKeyCode(CommandVPasteSpec.virtualKeyCode),
                    keyDown: true
                ),
                let keyUp = CGEvent(
                    keyboardEventSource: source,
                    virtualKey: CGKeyCode(CommandVPasteSpec.virtualKeyCode),
                    keyDown: false
                )
            else {
                return false
            }
            keyDown.flags = .maskCommand
            keyUp.flags = .maskCommand
            keyDown.post(tap: .cghidEventTap)
            keyUp.post(tap: .cghidEventTap)
            return true
        }
    }
#else
    /// Direct Paste is compiled out of this build; no Accessibility or CGEvent APIs exist here.
    enum DirectPasteAccess {
        static var isAccessibilityTrusted: Bool {
            false
        }

        @discardableResult
        static func requestAccessibilityPrompt() -> Bool {
            false
        }

        @discardableResult
        static func postCommandV() -> Bool {
            false
        }
    }
#endif
