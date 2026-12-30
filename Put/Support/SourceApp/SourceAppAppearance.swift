import Foundation
import SwiftUI

/// Pastel header tint derived from a Source app icon's dominant color.
nonisolated struct SourceAppTint: Equatable, Sendable {
    var red: Double
    var green: Double
    var blue: Double

    static let neutralGray = SourceAppTint(red: 0.44, green: 0.46, blue: 0.50)

    var color: Color {
        Color(red: red, green: green, blue: blue)
    }
}

/// Resolved Source app appearance ready to attach to a card presentation.
nonisolated struct ResolvedSourceAppAppearance: Sendable {
    var tint: SourceAppTint
    var icon: SendableSourceAppIcon
}

/// Serializes AppKit Source app lookup, cached `NSImage` handoff, and tint drawing.
///
/// Presenter tasks may enter this resolver from several executors. The shared
/// lock keeps `NSWorkspace` lookup and `NSImage` drawing/read usage serial while
/// the per-bundle caches remain lock-guarded for direct resolver callers. The
/// returned icon is treated as immutable after resolution; it is never resized
/// or mutated, only rendered or read into a private tint bitmap.
nonisolated enum SourceAppAppearanceResolver {
    private static let lock = NSLock()

    static func resolve(forBundleID bundleID: String?) -> ResolvedSourceAppAppearance {
        lock.lock()
        defer { lock.unlock() }
        let tint = SourceAppTintResolver.tint(forBundleID: bundleID)
        let icon = SendableSourceAppIcon(
            image: SourceAppIconResolver.icon(forBundleID: bundleID)
        )
        return ResolvedSourceAppAppearance(tint: tint, icon: icon)
    }
}
