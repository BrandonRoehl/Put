import Foundation
import Testing

@testable import Put

struct ImageFileExporterTests {
    @Test func primaryRepresentationOrderAndExtensionsAreDeterministic() async throws {
        let (root, exporter) = try ImageExportFixtures.makeExporter()
        defer { try? FileManager.default.removeItem(at: root) }

        let cases: [(reps: [(String, Data)], expectedExt: String, expectedBytes: Data)] = [
            (
                [
                    (PasteboardTypeName.tiff, ImageExportFixtures.tiffBytes),
                    (PasteboardTypeName.jpeg, ImageExportFixtures.jpegBytes),
                    (PasteboardTypeName.png, ImageExportFixtures.pngBytes),
                ],
                "png",
                ImageExportFixtures.pngBytes
            ),
            (
                [
                    (PasteboardTypeName.tiff, ImageExportFixtures.tiffBytes),
                    (PasteboardTypeName.jpeg, ImageExportFixtures.jpegBytes),
                ],
                "jpeg",
                ImageExportFixtures.jpegBytes
            ),
            (
                [
                    (PasteboardTypeName.tiff, ImageExportFixtures.tiffBytes),
                    ("public.heic", ImageExportFixtures.heicBytes),
                ],
                "heic",
                ImageExportFixtures.heicBytes
            ),
            (
                [
                    (PasteboardTypeName.tiff, ImageExportFixtures.tiffBytes),
                    ("public.heif", ImageExportFixtures.heifBytes),
                ],
                "heif",
                ImageExportFixtures.heifBytes
            ),
            (
                [
                    ("org.webmproject.webp", Data([0x52, 0x49, 0x46, 0x46])),
                    ("public.image", Data([1, 2, 3])),
                ],
                "webp",
                Data([0x52, 0x49, 0x46, 0x46])
            ),
            (
                [
                    ("public.gif", Data([0x47, 0x49, 0x46])),
                    ("org.webmproject.webp", Data([0x52, 0x49, 0x46, 0x46])),
                ],
                "gif",
                Data([0x47, 0x49, 0x46])
            ),
            (
                [(PasteboardTypeName.tiff, ImageExportFixtures.tiffBytes)],
                "tiff",
                ImageExportFixtures.tiffBytes
            ),
            (
                [(PasteboardTypeName.utf8PlainText, Data("not image".utf8)), ("public.image", Data([1, 2, 3]))],
                "png",
                Data([1, 2, 3])
            ),
        ]

        for testCase in cases {
            let snapshot = PasteboardSnapshot(
                items: [ImageExportFixtures.item(testCase.reps)]
            )
            let register = try ImageExportFixtures.register(snapshot: snapshot)
            let exported = try await exporter.exportImageFiles(for: register)
            let url = try #require(exported[0])
            #expect(url.lastPathComponent == "0.\(testCase.expectedExt)")
            #expect(
                url.deletingLastPathComponent().lastPathComponent == register.id.uuidString
            )
            #expect(try Data(contentsOf: url) == testCase.expectedBytes)
        }
    }

    @Test func writesExactBytesAtDeterministicPathsAndIsIdempotentRepairingDamagedFiles()
        async throws
    {
        let (root, exporter) = try ImageExportFixtures.makeExporter()
        defer { try? FileManager.default.removeItem(at: root) }
        let snapshot = PasteboardSnapshot(items: [
            ImageExportFixtures.pngItem(),
            ImageExportFixtures.item([(PasteboardTypeName.jpeg, ImageExportFixtures.jpegBytes)]),
        ])
        let register = try ImageExportFixtures.register(snapshot: snapshot)

        let first = try await exporter.exportImageFiles(for: register)
        let pngURL = try #require(first[0])
        let jpegURL = try #require(first[1])
        #expect(pngURL.path == exporter.fileURL(for: register.id, itemIndex: 0, fileExtension: "png").path)
        #expect(jpegURL.path == exporter.fileURL(for: register.id, itemIndex: 1, fileExtension: "jpeg").path)
        #expect(try Data(contentsOf: pngURL) == ImageExportFixtures.pngBytes)
        #expect(try Data(contentsOf: jpegURL) == ImageExportFixtures.jpegBytes)

        // A second export of the unchanged Register reuses the existing files.
        let oldDate = Date(timeIntervalSince1970: 1_234)
        try FileManager.default.setAttributes(
            [.modificationDate: oldDate],
            ofItemAtPath: pngURL.path
        )
        let second = try await exporter.exportImageFiles(for: register)
        #expect(second == first)
        let attributes = try FileManager.default.attributesOfItem(atPath: pngURL.path)
        let modificationDate = try #require(attributes[.modificationDate] as? Date)
        #expect(abs(modificationDate.timeIntervalSince(oldDate)) < 0.001)

        // A damaged file is recreated with the exact bytes.
        try Data("damaged".utf8).write(to: pngURL)
        let repaired = try await exporter.exportImageFiles(for: register)
        #expect(repaired == first)
        #expect(try Data(contentsOf: pngURL) == ImageExportFixtures.pngBytes)

        // A missing file is recreated on demand at the same deterministic path.
        try FileManager.default.removeItem(at: jpegURL)
        let recreated = try await exporter.exportImageFiles(for: register)
        #expect(recreated == first)
        #expect(try Data(contentsOf: jpegURL) == ImageExportFixtures.jpegBytes)
    }

    @Test func exporterReportsMissingSnapshotAndNoUsableImage() async throws {
        let (root, exporter) = try ImageExportFixtures.makeExporter()
        defer { try? FileManager.default.removeItem(at: root) }

        let missingSnapshot = try ImageExportFixtures.register(snapshot: nil)
        do {
            _ = try await exporter.exportImageFiles(for: missingSnapshot)
            Issue.record("Expected missing snapshot to throw")
        } catch let error as ImageFileExportError {
            #expect(error == .missingSnapshot)
        }

        let unusable = EmptypngSnapshot.make()
        let unusableRegister = try ImageExportFixtures.register(snapshot: unusable)
        do {
            _ = try await exporter.exportImageFiles(for: unusableRegister)
            Issue.record("Expected no usable image to throw")
        } catch let error as ImageFileExportError {
            #expect(error == .noUsableImage)
        }

        let textRegister = try ImageExportFixtures.register(
            kind: .text,
            snapshot: .plainText("Hello"),
            text: "Hello"
        )
        #expect(try await exporter.exportImageFiles(for: textRegister).isEmpty)
    }

    private enum EmptypngSnapshot {
        static func make() -> PasteboardSnapshot {
            PasteboardSnapshot(items: [
                PasteboardItemSnapshot(representations: [
                    PasteboardRepresentationSnapshot(type: PasteboardTypeName.png, data: Data())
                ])
            ])
        }
    }
}
