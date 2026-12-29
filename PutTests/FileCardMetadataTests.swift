import Foundation
import Testing

@testable import Put

@MainActor
struct FileCardMetadataTests {
    private func rep(_ type: String, _ data: Data) -> PasteboardRepresentationSnapshot {
        PasteboardRepresentationSnapshot(type: type, data: data)
    }

    private func fileRep(_ path: String) -> PasteboardRepresentationSnapshot {
        rep(PasteboardTypeName.fileURL, Data("file://\(path)".utf8))
    }

    private func register(
        snapshot: PasteboardSnapshot,
        metadata: LocalRegisterMetadata? = nil
    ) throws -> RegisterSnapshot {
        RegisterSnapshot(
            id: UUID(),
            putboardID: PutboardIdentifiers.clipboardHistory,
            kind: snapshot.registerKind ?? .files,
            text: snapshot.plainTextProjection,
            sourceAppName: "Finder",
            snapshotPayload: try JSONEncoder().encode(snapshot),
            localMetadataPayload: try metadata.map { try JSONEncoder().encode($0) },
            isSyncEligible: false,
            captureTime: CaptureTestSupport.baseTime,
            entryTime: CaptureTestSupport.baseTime,
            updatedAt: CaptureTestSupport.baseTime
        )
    }

    @Test func fileSymbolsLabelsAndFootersFollowKindsAndCounts() throws {
        let single = PasteboardSnapshot(items: [
            PasteboardItemSnapshot(representations: [fileRep("/tmp/report.pdf")])
        ])
        let singleMeta = RegisterCardMetadata.make(
            for: try register(snapshot: single)
        )
        #expect(singleMeta.kindLabel == "File")
        #expect(singleMeta.symbolName == "text.rectangle.page")
        #expect(singleMeta.footerText == "1 file")
        #expect(singleMeta.items.first?.filePreview?.name == "report.pdf")
        #expect(singleMeta.items.first?.filePreview?.isZip == false)

        let zip = PasteboardSnapshot(items: [
            PasteboardItemSnapshot(representations: [fileRep("/tmp/archive.zip")])
        ])
        let zipMeta = RegisterCardMetadata.make(for: try register(snapshot: zip))
        #expect(zipMeta.symbolName == "zipper.page")
        #expect(zipMeta.footerText == "1 file")

        let seven = PasteboardSnapshot(
            items: (1...7).map { index in
                PasteboardItemSnapshot(
                    representations: [fileRep("/tmp/file\(index).txt")]
                )
            }
        )
        let sevenMeta = RegisterCardMetadata.make(for: try register(snapshot: seven))
        #expect(sevenMeta.kindLabel == "Files")
        #expect(sevenMeta.symbolName == "book.pages")
        #expect(sevenMeta.template == .files)
        #expect(sevenMeta.footerText == "7 files")
        #expect(sevenMeta.items.count == 7)
        #expect(sevenMeta.items.compactMap(\.filePreview?.name) == (1...7).map { "file\($0).txt" })
    }

    @Test func copiedFileUsesStoredDisplayNameAndMissingReferenceOverridesCard() throws {
        let path = "/tmp/original-name.txt"
        let snapshot = PasteboardSnapshot(items: [
            PasteboardItemSnapshot(representations: [fileRep(path)])
        ])
        let metadata = LocalRegisterMetadata(
            storageMode: .storeCopies,
            files: [
                FileReferenceMetadata(
                    itemIndex: 0,
                    representationIndex: 0,
                    elementIndex: 0,
                    displayName: "shown.txt",
                    originalPath: "/tmp/original-name.txt",
                    kind: .managedCopy(relativePath: "group/0/shown.txt"),
                    managedByteCount: 12
                )
            ]
        )
        let register = try register(snapshot: snapshot, metadata: metadata)
        let healthy = RegisterCardMetadata.make(for: register)
        #expect(healthy.kindLabel == "File")
        #expect(healthy.items.first?.filePreview?.name == "shown.txt")

        let missing = RegisterCardMetadata.make(
            for: register,
            missingReferences: [
                MissingFileReference(index: 0, displayName: "shown.txt")
            ]
        )
        #expect(missing.kindLabel == "Missing File")
        #expect(missing.symbolName == "questionmark.text.page")
        #expect(missing.hasMissingReference)
        #expect(missing.footerText == "1 file")
        #expect(
            missing.missingReferences == [
                MissingFileReference(index: 0, displayName: "shown.txt")
            ])
        #expect(missing.items.first?.filePreview?.isMissing == true)
        #expect(missing.items.first?.filePreview?.missingReferenceIndex == 0)
        #expect(register.text == "/tmp/original-name.txt")
        #expect(register.searchableText.contains("shown.txt"))
    }

    @Test func mixedFileSnapshotWithMissingReferenceKeepsFirstKindAndOverride() throws {
        let snapshot = PasteboardSnapshot(items: [
            PasteboardItemSnapshot(representations: [fileRep("/tmp/a.txt")]),
            PasteboardItemSnapshot(representations: [
                rep(PasteboardTypeName.utf8PlainText, Data("caption".utf8))
            ]),
        ])
        let metadata = LocalRegisterMetadata(
            storageMode: .reference,
            files: [
                FileReferenceMetadata(
                    itemIndex: 0,
                    representationIndex: 0,
                    elementIndex: 0,
                    displayName: "a.txt",
                    originalPath: "/tmp/a.txt",
                    kind: .managedCopy(relativePath: "unused")
                )
            ]
        )
        let register = try register(snapshot: snapshot, metadata: metadata)
        let basic = RegisterCardMetadata.make(for: register)
        #expect(basic.kind == .files)
        #expect(basic.kindLabel == "File")
        #expect(basic.template == .mixed)
        #expect(basic.footerText == "2 items")

        let missing = RegisterCardMetadata.make(
            for: register,
            missingReferences: [MissingFileReference(index: 0, displayName: "a.txt")]
        )
        #expect(missing.kindLabel == "Missing File")
        #expect(missing.symbolName == "questionmark.text.page")
        #expect(missing.template == .mixed)
        #expect(missing.footerText == "2 items")
        #expect(missing.items.first?.filePreview?.missingReferenceIndex == 0)
    }
}

private extension RegisterCardPreviewItem {
    var filePreview: (name: String, isZip: Bool, isMissing: Bool, missingReferenceIndex: Int?)? {
        if case .file(let name, let isZip, let isMissing, let missingReferenceIndex) = self {
            return (name, isZip, isMissing, missingReferenceIndex)
        }
        return nil
    }
}
