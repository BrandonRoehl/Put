@preconcurrency import AppKit

private struct SourceAppIconCacheEntry {
    let image: NSImage?
}

private nonisolated final class SourceAppIconCache: @unchecked Sendable {
    private let lock = NSLock()
    private var entries: [String: SourceAppIconCacheEntry] = [:]

    func icon(for bundleID: String, resolve: () -> NSImage?) -> NSImage? {
        lock.lock()
        defer { lock.unlock() }
        if let cached = entries[bundleID] {
            return cached.image
        }
        let resolved = resolve()
        entries[bundleID] = SourceAppIconCacheEntry(image: resolved)
        return resolved
    }
}

/// Resolves real app icons from installed bundles with a generic fallback.
nonisolated enum SourceAppIconResolver {
    private static let cache = SourceAppIconCache()

    static func icon(forBundleID bundleID: String?) -> NSImage {
        iconIfInstalled(forBundleID: bundleID) ?? fallbackIcon()
    }

    static func iconIfInstalled(forBundleID bundleID: String?) -> NSImage? {
        guard let bundleID else { return nil }
        return cache.icon(for: bundleID) {
            resolveIcon(forBundleID: bundleID)
        }
    }

    private static func resolveIcon(forBundleID bundleID: String) -> NSImage? {
        guard let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else {
            return nil
        }
        return NSWorkspace.shared.icon(forFile: appURL.path)
    }

    static func fallbackIcon() -> NSImage {
        if let named = NSImage(named: NSImage.applicationIconName) {
            return named
        }
        if let symbol = NSImage(systemSymbolName: "app.fill", accessibilityDescription: "App") {
            return symbol
        }
        return NSImage(size: NSSize(width: 32, height: 32))
    }
}
