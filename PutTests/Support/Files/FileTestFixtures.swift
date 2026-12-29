import Foundation

@testable import Put

enum FileTestFixtures {
    static func makeTempDirectory(_ prefix: String = "Files") throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("PutTests-\(prefix)-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    @discardableResult
    static func writeFile(
        _ name: String,
        in directory: URL,
        bytes: Data? = nil
    ) throws -> URL {
        let url = directory.appendingPathComponent(name)
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try (bytes ?? Data("contents of \(name)".utf8)).write(to: url)
        return url
    }

    static func fileItem(_ url: URL) -> PasteboardItemSnapshot {
        PasteboardItemSnapshot(
            representations: [
                PasteboardRepresentationSnapshot(
                    type: PasteboardTypeName.fileURL,
                    data: Data(url.absoluteString.utf8)
                )
            ]
        )
    }

    static func snapshot(files: [URL]) -> PasteboardSnapshot {
        PasteboardSnapshot(items: files.map(fileItem))
    }

    static func legacyFilenamesItem(paths: [String]) throws -> PasteboardItemSnapshot {
        let data = try PropertyListSerialization.data(
            fromPropertyList: paths,
            format: .binary,
            options: 0
        )
        return PasteboardItemSnapshot(
            representations: [
                PasteboardRepresentationSnapshot(
                    type: PasteboardTypeName.legacyFilenames,
                    data: data
                )
            ]
        )
    }

    static func imageSnapshot(types: [(String, Data)]) -> PasteboardSnapshot {
        PasteboardSnapshot(
            items: types.map { type, data in
                PasteboardItemSnapshot(
                    representations: [
                        PasteboardRepresentationSnapshot(type: type, data: data)
                    ]
                )
            }
        )
    }
}
