import Foundation

/// A boolean build setting as written in an xcconfig or the project file.
enum BuildFlag: Equatable, Sendable {
    case yes
    case no

    init(rawValue: String) {
        switch rawValue.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
        case "YES", "TRUE", "1":
            self = .yes
        case "NO", "FALSE", "0":
            self = .no
        default:
            self = .no
        }
    }

    var isEnabled: Bool {
        self == .yes
    }
}

/// The distribution channels Put can be built for.
enum DistributionMode: String, Equatable, Sendable {
    case direct
    case macAppStore
}

/// Effective build capabilities after applying distribution rules.
struct BuildCapabilities: Equatable, Sendable {
    let distribution: DistributionMode
    let directPasteSupported: Bool

    static func resolved(
        distribution: DistributionMode,
        directPasteFlag: BuildFlag
    ) -> BuildCapabilities {
        let supported = distribution == .macAppStore ? false : directPasteFlag.isEnabled
        return BuildCapabilities(distribution: distribution, directPasteSupported: supported)
    }
}

/// Gates Direct Paste behavior from the build flag and the user's toggle.
struct DirectPasteGate: Equatable, Sendable {
    let isSupported: Bool

    func allowsDirectPaste(whenEnabled isEnabled: Bool) -> Bool {
        isSupported && isEnabled
    }
}
