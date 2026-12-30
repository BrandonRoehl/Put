import Foundation

nonisolated struct BookmarkResolution: Equatable, Sendable {
    var url: URL
    var isStale: Bool
}

/// Injectable security-scoped bookmark seam; tests use an in-memory fake.
nonisolated protocol BookmarkProviding: AnyObject {
    func createBookmark(for url: URL) throws -> Data
    func resolve(_ data: Data) throws -> BookmarkResolution
    func startAccessing(_ url: URL) -> Bool
    func stopAccessing(_ url: URL)
}

/// Production provider using security-scoped bookmark APIs.
nonisolated final class SystemSecurityScopedBookmarkProvider: BookmarkProviding {
    func createBookmark(for url: URL) throws -> Data {
        try url.bookmarkData(
            options: [.withSecurityScope],
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        )
    }

    func resolve(_ data: Data) throws -> BookmarkResolution {
        var isStale = false
        let url = try URL(
            resolvingBookmarkData: data,
            options: [.withSecurityScope],
            relativeTo: nil,
            bookmarkDataIsStale: &isStale
        )
        return BookmarkResolution(url: url, isStale: isStale)
    }

    func startAccessing(_ url: URL) -> Bool {
        url.startAccessingSecurityScopedResource()
    }

    func stopAccessing(_ url: URL) {
        url.stopAccessingSecurityScopedResource()
    }
}
