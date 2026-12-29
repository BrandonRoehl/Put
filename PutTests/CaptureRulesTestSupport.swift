import AppKit
import Foundation

@testable import Put

@MainActor
final class FakeAppChooser: AppChoosing {
    var result: [ExcludedApp] = []
    private(set) var calls = 0

    func chooseApplications() -> [ExcludedApp] {
        calls += 1
        return result
    }
}

@MainActor
final class FakeAppIconProvider: AppIconProviding {
    let fallback = NSImage(size: NSSize(width: 18, height: 18))
    var icons: [String: NSImage] = [:]
    private(set) var requestedBundleIDs: [String] = []

    func icon(for app: ExcludedApp) -> NSImage {
        requestedBundleIDs.append(app.bundleID)
        return icons[app.bundleID] ?? fallback
    }
}

enum CaptureRulesTestSupport {
    static func makeAppBundle(
        named name: String,
        in root: URL,
        bundleID: String,
        displayName: String? = nil,
        bundleName: String? = nil
    ) throws -> URL {
        let appURL = root.appendingPathComponent(name, isDirectory: true)
        let contents = appURL.appendingPathComponent("Contents", isDirectory: true)
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        var info: [String: Any] = ["CFBundleIdentifier": bundleID]
        if let displayName { info["CFBundleDisplayName"] = displayName }
        if let bundleName { info["CFBundleName"] = bundleName }
        let data = try PropertyListSerialization.data(
            fromPropertyList: info,
            format: .xml,
            options: 0
        )
        try data.write(to: contents.appendingPathComponent("Info.plist"))
        return appURL
    }
}
