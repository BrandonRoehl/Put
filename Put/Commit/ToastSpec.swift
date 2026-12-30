import Foundation

/// Presentation and timing instructions for a Liquid Glass toast.
nonisolated struct ToastSpec: Equatable, Sendable {
    var message: String
    var keycap: String?
    var fadeIn: Double
    var hold: Double
    var fadeOut: Double

    static let defaultFadeIn = 0.15
    static let defaultHold = 2.0
    static let defaultFadeOut = 0.3

    static func copyOnly(for register: RegisterSnapshot) -> ToastSpec {
        ToastSpec(
            message: "\(copyNoun(for: register)) put on system clipboard",
            keycap: "⌘V",
            fadeIn: defaultFadeIn,
            hold: defaultHold,
            fadeOut: defaultFadeOut
        )
    }

    static func directPaste(for register: RegisterSnapshot) -> ToastSpec {
        ToastSpec(
            message: "\(copyNoun(for: register)) put directly",
            keycap: nil,
            fadeIn: defaultFadeIn,
            hold: defaultHold,
            fadeOut: defaultFadeOut
        )
    }

    /// Kind label for the committed Register, using footer counts when plural.
    static func copyNoun(for register: RegisterSnapshot) -> String {
        let snapshot = register.capturedSnapshot
        let itemCount = snapshot.map(\.items.count) ?? (register.text == nil ? 0 : 1)
        let kind = snapshot?.registerKind ?? register.kind
        let allFiles =
            snapshot?.allItemsAreFiles == true
            || (snapshot == nil && kind == .files)
        let allImages =
            snapshot?.allItemsAreImages == true
            || (snapshot == nil && kind == .image)
        let fileCount = snapshot?.fileCount ?? register.localMetadata?.files.count ?? 0
        let imageCount = snapshot?.imageCount ?? 0
        return RegisterContentNaming.toastNoun(
            kind: kind,
            itemCount: itemCount,
            allFiles: allFiles,
            allImages: allImages,
            fileCount: fileCount,
            imageCount: imageCount
        )
    }

    static func notice(message: String) -> ToastSpec {
        ToastSpec(
            message: message,
            keycap: nil,
            fadeIn: defaultFadeIn,
            hold: defaultHold,
            fadeOut: defaultFadeOut
        )
    }

    var totalDuration: Double {
        fadeIn + hold + fadeOut
    }

    var accessibilityAnnouncement: String {
        if keycap == "⌘V" {
            return message + ". Press Command V to paste."
        }
        return message
    }
}

protocol ToastPresenting: AnyObject {
    func show(_ spec: ToastSpec)
}
