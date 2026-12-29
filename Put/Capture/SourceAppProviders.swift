import AppKit
import Carbon

@MainActor
protocol FrontmostAppProviding: AnyObject {
    func frontmostApp() -> SourceApp?
}

@MainActor
final class WorkspaceFrontmostAppProvider: FrontmostAppProviding {
    func frontmostApp() -> SourceApp? {
        guard let application = NSWorkspace.shared.frontmostApplication else {
            return nil
        }
        return SourceApp(
            bundleID: application.bundleIdentifier,
            name: application.localizedName
        )
    }
}

@MainActor
protocol SecureInputProviding: AnyObject {
    var isSecureInputEnabled: Bool { get }
}

@MainActor
final class SystemSecureInputProvider: SecureInputProviding {
    var isSecureInputEnabled: Bool {
        IsSecureEventInputEnabled()
    }
}
