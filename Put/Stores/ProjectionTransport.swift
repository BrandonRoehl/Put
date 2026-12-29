import Foundation

enum ProjectionTransportError: Error, Equatable {
    case stopped
}

/// Transport seam for the separate projection store.
/// Production uses SwiftData configured with CloudKit automatic; tests use fakes or `.none`.
@MainActor
protocol ProjectionTransport: AnyObject {
    func upload(_ snapshot: ProjectionSnapshot) throws
    func currentSnapshot() throws -> ProjectionSnapshot
    func stop()
}
