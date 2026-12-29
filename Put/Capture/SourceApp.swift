import Foundation

/// The frontmost application recorded as a Register's Source app.
struct SourceApp: Equatable, Sendable {
    var bundleID: String?
    var name: String?
}
