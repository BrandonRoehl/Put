import AppKit
import UniformTypeIdentifiers

/// Injectable standard application chooser seam.
@MainActor
protocol AppChoosing: AnyObject {
    func chooseApplications() -> [ExcludedApp]
}

/// Real `NSOpenPanel` chooser restricted to `.app` bundles.
@MainActor
final class OpenPanelAppChooser: AppChoosing {
    func chooseApplications() -> [ExcludedApp] {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.allowsMultipleSelection = true
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.canCreateDirectories = false
        panel.treatsFilePackagesAsDirectories = false
        panel.prompt = "Add"
        guard panel.runModal() == .OK else { return [] }
        return panel.urls.compactMap(ExcludedApp.init(applicationURL:))
    }
}
