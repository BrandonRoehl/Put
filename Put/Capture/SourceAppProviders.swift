import AppKit
import Carbon

protocol FrontmostAppProviding: AnyObject {
    func frontmostApp() -> SourceApp?
}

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

protocol SecureInputProviding: AnyObject {
    var isSecureInputEnabled: Bool { get }
}

final class SystemSecureInputProvider: SecureInputProviding {
    var isSecureInputEnabled: Bool {
        IsSecureEventInputEnabled()
    }
}
