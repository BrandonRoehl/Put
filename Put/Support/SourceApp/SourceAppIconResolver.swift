import AppKit

/// Resolves real app icons from installed bundles with a generic fallback.
enum SourceAppIconResolver {
    static func icon(forBundleID bundleID: String?) -> NSImage {
        iconIfInstalled(forBundleID: bundleID) ?? fallbackIcon()
    }

    static func iconIfInstalled(forBundleID bundleID: String?) -> NSImage? {
        guard let bundleID,
            let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)
        else {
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
