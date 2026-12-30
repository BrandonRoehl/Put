import AppKit

/// Resolves real app icons from installed bundles with a generic fallback.
private enum SourceAppIconCacheEntry {
    case resolved(NSImage?)
}

enum SourceAppIconResolver {
    private static var cache: [String: SourceAppIconCacheEntry] = [:]

    static func icon(forBundleID bundleID: String?) -> NSImage {
        iconIfInstalled(forBundleID: bundleID) ?? fallbackIcon()
    }

    static func iconIfInstalled(forBundleID bundleID: String?) -> NSImage? {
        guard let bundleID else { return nil }
        if let cached = cache[bundleID] {
            switch cached {
            case .resolved(let icon):
                return icon
            }
        }
        let resolved = resolveIcon(forBundleID: bundleID)
        cache[bundleID] = .resolved(resolved)
        return resolved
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
