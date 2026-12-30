import Foundation

/// Presentation and timing instructions for a Liquid Glass toast.
nonisolated struct ToastSpec: Equatable, Sendable {
    var message: String
    var keycap: String?
    var fadeIn: Double
    var hold: Double
    var fadeOut: Double

    static let copyOnlyMessage = "Snippet put on system clipboard"
    static let copyOnly = ToastSpec(
        message: copyOnlyMessage,
        keycap: "⌘V",
        fadeIn: 0.15,
        hold: 2.0,
        fadeOut: 0.3
    )

    static func notice(message: String) -> ToastSpec {
        ToastSpec(message: message, keycap: nil, fadeIn: 0.15, hold: 2.0, fadeOut: 0.3)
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
