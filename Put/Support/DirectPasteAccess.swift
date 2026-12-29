#if PUT_DIRECT_PASTE_SUPPORTED
    import ApplicationServices

    /// Accessibility access used only by builds that compile in Direct Paste.
    enum DirectPasteAccess {
        static var isAccessibilityTrusted: Bool {
            AXIsProcessTrusted()
        }
    }
#else
    /// Direct Paste is compiled out of this build; Accessibility is never touched.
    enum DirectPasteAccess {
        static var isAccessibilityTrusted: Bool {
            false
        }
    }
#endif
