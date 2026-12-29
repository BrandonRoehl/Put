import AppKit

/// Injectable icon seam for excluded application rows.
@MainActor
protocol AppIconProviding: AnyObject {
    func icon(for app: ExcludedApp) -> NSImage
}

/// Resolves an app icon from a stored path or installed bundle ID, with a generic fallback.
@MainActor
final class AppIconProvider: AppIconProviding {
    private let fileExists: (String) -> Bool
    private let loadIcon: (String) -> NSImage?
    private let installedAppURL: (String) -> URL?
    private let fallbackIcon: () -> NSImage

    init(
        fileExists: @escaping (String) -> Bool = {
            FileManager.default.fileExists(atPath: $0)
        },
        loadIcon: @escaping (String) -> NSImage? = {
            NSWorkspace.shared.icon(forFile: $0)
        },
        installedAppURL: @escaping (String) -> URL? = {
            NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0)
        },
        fallbackIcon: (() -> NSImage)? = nil
    ) {
        self.fileExists = fileExists
        self.loadIcon = loadIcon
        self.installedAppURL = installedAppURL
        self.fallbackIcon = fallbackIcon ?? { SourceAppIconResolver.fallbackIcon() }
    }

    func icon(for app: ExcludedApp) -> NSImage {
        if let path = app.path, fileExists(path), let icon = loadIcon(path) {
            return icon
        }
        if let url = installedAppURL(app.bundleID), let icon = loadIcon(url.path) {
            return icon
        }
        return fallbackIcon()
    }
}
