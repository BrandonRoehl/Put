import Foundation

/// A Source app excluded from capture, stored by bundle identifier plus display name.
/// A stored path is optional and only used to resolve the app icon when available.
struct ExcludedApp: Codable, Equatable, Hashable, Identifiable, Sendable {
    let bundleID: String
    let name: String
    var path: String?

    var id: String { bundleID }

    init(bundleID: String, name: String, path: String? = nil) {
        self.bundleID = bundleID
        self.name = name
        self.path = path
    }

    /// Keychain Access bundle identifier (`Keychain Access.app`).
    static let keychainAccessBundleID = "com.apple.keychainaccess"
    /// 1Password bundle identifier (`1Password.app`).
    static let onePasswordBundleID = "com.1password.1password"

    static let keychainAccess = ExcludedApp(
        bundleID: keychainAccessBundleID,
        name: "Keychain Access"
    )
    static let onePassword = ExcludedApp(
        bundleID: onePasswordBundleID,
        name: "1Password"
    )
    static let seeded = [keychainAccess, onePassword]
}

extension ExcludedApp {
    /// Resolves an application bundle into an excluded-app entry.
    init?(applicationURL url: URL) {
        guard url.pathExtension.lowercased() == "app",
            let bundle = Bundle(url: url),
            let bundleID = bundle.bundleIdentifier,
            !bundleID.isEmpty
        else {
            return nil
        }
        let displayName =
            (bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
            ?? (bundle.object(forInfoDictionaryKey: "CFBundleName") as? String)
        let name: String
        if let displayName, !displayName.isEmpty {
            name = displayName
        } else {
            name = url.deletingPathExtension().lastPathComponent
        }
        self.init(bundleID: bundleID, name: name, path: url.path)
    }
}
