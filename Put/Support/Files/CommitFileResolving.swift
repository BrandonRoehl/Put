import Foundation

/// Narrow, nonisolated seam for resolving tracked file references into an
/// immutable pasteboard snapshot during commit planning.
///
/// The broader `FileReferenceServicing` interface also contains MainActor
/// capture, relink, and store operations. Commit planning only needs immutable
/// snapshot resolution, so it crosses through this Sendable interface instead.
nonisolated protocol CommitFileResolving: Sendable {
    @concurrent
    func resolvedCommitSnapshot(for register: RegisterSnapshot) async -> PasteboardSnapshot?
}
