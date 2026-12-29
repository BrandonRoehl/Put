import Foundation
import Testing

@testable import Put

@MainActor
struct FileDisplayNameTests {
    @Test func fileDisplayNamePreservesFallbackModes() {
        let file = URL(string: "file:///tmp/doc.txt")!
        let root = URL(string: "file:///")!

        #expect(FileDisplayName.displayName(for: file) == "doc.txt")
        #expect(FileDisplayName.displayName(for: file, usePathWhenUnnamed: true) == "doc.txt")
        #expect(FileDisplayName.displayName(for: root) == "File")
        #expect(FileDisplayName.displayName(for: root, usePathWhenUnnamed: true) == "/")
        let noURL: URL? = nil
        #expect(FileDisplayName.displayName(for: noURL) == "File")
        #expect(FileDisplayName.displayName(for: Optional(file)) == "doc.txt")
    }
}
