import Foundation
import Testing

@testable import Put

@MainActor
struct CardMetadataTests {
    private func rep(_ type: String, _ string: String) -> PasteboardRepresentationSnapshot {
        PasteboardRepresentationSnapshot(type: type, data: Data(string.utf8))
    }

    private func register(
        kind: RegisterKind,
        items: [PasteboardItemSnapshot],
        text: String?,
        app: String? = "Safari"
    ) throws -> RegisterSnapshot {
        let snapshot = PasteboardSnapshot(items: items)
        return RegisterSnapshot(
            id: UUID(),
            putboardID: PutboardIdentifiers.clipboardHistory,
            kind: kind,
            text: text,
            sourceAppName: app,
            snapshotPayload: try JSONEncoder().encode(snapshot),
            isSyncEligible: kind.supportsSync,
            captureTime: CaptureTestSupport.baseTime,
            entryTime: CaptureTestSupport.baseTime,
            updatedAt: CaptureTestSupport.baseTime
        )
    }

    @Test func singleTextRichAndLinkMetadataUseCorrectSymbolsTemplatesAndGraphemeCounts() throws {
        let textString = "Cafe\u{301} 👍"
        let textRegister = try register(
            kind: .text,
            items: [
                PasteboardItemSnapshot(representations: [
                    rep(PasteboardTypeName.utf8PlainText, textString)
                ])
            ],
            text: textString
        )
        let text = RegisterCardMetadata.make(for: textRegister)
        #expect(text.kindLabel == "Text")
        #expect(text.symbolName == "text.page")
        #expect(text.template == .ruledPaper)
        #expect(text.footerText == "\(textString.count) characters")
        #expect(text.plainProjectionCharacterCount == textString.count)
        #expect(text.accessibilityLabel == "Text, \(textString.count) characters, Safari")

        let richText = try register(
            kind: .richText,
            items: [
                PasteboardItemSnapshot(representations: [
                    rep(PasteboardTypeName.rtf, "rtf-bytes"),
                    rep(PasteboardTypeName.utf8PlainText, "Hello rich"),
                ])
            ],
            text: "Hello rich"
        )
        let rich = RegisterCardMetadata.make(for: richText)
        #expect(rich.kindLabel == "Rich Text")
        #expect(rich.symbolName == "richtext.page")
        #expect(rich.template == .richText)
        #expect(rich.footerText == "10 characters")
        if case .richText(let data, let plain) = try #require(rich.items.first) {
            #expect(data != nil)
            #expect(plain == "Hello rich")
        } else {
            Issue.record("Expected rich text preview item")
        }

        let linkRegister = try register(
            kind: .link,
            items: [
                PasteboardItemSnapshot(representations: [
                    rep(PasteboardTypeName.url, "https://example.com")
                ])
            ],
            text: "https://example.com"
        )
        let link = RegisterCardMetadata.make(for: linkRegister)
        #expect(link.kindLabel == "Link")
        #expect(link.symbolName == "link")
        #expect(link.template == .link)
        #expect(link.footerText == "\(("https://example.com" as String).count) characters")
        if case .link(let urlText) = try #require(link.items.first) {
            #expect(urlText == "https://example.com")
        } else {
            Issue.record("Expected link preview item")
        }
    }

    @Test func fileAndImageMetadataApplyCountsLabelsSymbolsAndTemplates() throws {
        let singleFile = try register(
            kind: .files,
            items: [
                PasteboardItemSnapshot(representations: [
                    rep(PasteboardTypeName.fileURL, "file:///tmp/report.pdf")
                ])
            ],
            text: "/tmp/report.pdf"
        )
        let file = RegisterCardMetadata.make(for: singleFile)
        #expect(file.kindLabel == "File")
        #expect(file.symbolName == "text.rectangle.page")
        #expect(file.template == .files)
        #expect(file.footerText == "1 file")

        let singleZip = try register(
            kind: .files,
            items: [
                PasteboardItemSnapshot(representations: [
                    rep(PasteboardTypeName.fileURL, "file:///tmp/bundle.zip")
                ])
            ],
            text: "/tmp/bundle.zip"
        )
        #expect(RegisterCardMetadata.make(for: singleZip).symbolName == "zipper.page")

        let multipleFiles = try register(
            kind: .files,
            items: [
                PasteboardItemSnapshot(representations: [
                    rep(PasteboardTypeName.fileURL, "file:///tmp/a.txt")
                ]),
                PasteboardItemSnapshot(representations: [
                    rep(PasteboardTypeName.fileURL, "file:///tmp/b.zip")
                ]),
            ],
            text: "/tmp/a.txt\n/tmp/b.zip"
        )
        let files = RegisterCardMetadata.make(for: multipleFiles)
        #expect(files.kindLabel == "Files")
        #expect(files.symbolName == "book.pages")
        #expect(files.template == .files)
        #expect(files.footerText == "2 files")

        let singleImage = try register(
            kind: .image,
            items: [
                PasteboardItemSnapshot(representations: [
                    rep(PasteboardTypeName.png, "png")
                ])
            ],
            text: nil
        )
        let image = RegisterCardMetadata.make(for: singleImage)
        #expect(image.kindLabel == "Image")
        #expect(image.symbolName == "photo")
        #expect(image.template == .image)
        #expect(image.footerText == "1 image")

        let multipleImages = try register(
            kind: .image,
            items: [
                PasteboardItemSnapshot(representations: [rep(PasteboardTypeName.png, "a")]),
                PasteboardItemSnapshot(representations: [rep(PasteboardTypeName.tiff, "b")]),
            ],
            text: nil
        )
        let images = RegisterCardMetadata.make(for: multipleImages)
        #expect(images.kindLabel == "Image")
        #expect(images.footerText == "2 images")
    }

    @Test func mixedMultiItemUsesFirstKindItemCountPreviewAndAccessibility() throws {
        let mixed = try register(
            kind: .text,
            items: [
                PasteboardItemSnapshot(representations: [
                    rep(PasteboardTypeName.utf8PlainText, "first")
                ]),
                PasteboardItemSnapshot(representations: [
                    rep(PasteboardTypeName.png, "image")
                ]),
                PasteboardItemSnapshot(representations: [
                    rep(PasteboardTypeName.utf8PlainText, "third")
                ]),
            ],
            text: "first\nthird"
        )
        let metadata = RegisterCardMetadata.make(for: mixed)
        #expect(metadata.kindLabel == "Text")
        #expect(metadata.symbolName == "text.page")
        #expect(metadata.template == .mixed)
        #expect(metadata.footerText == "3 items")
        #expect(metadata.isMultiItem)
        #expect(metadata.items.count == 3)
        #expect(metadata.plainProjectionCharacterCount == "first\nthird".count)
        #expect(metadata.accessibilityLabel == "Text, 3 items, Safari")
    }

    @Test func missingReferenceHookAndPlainTextGlyphAreExposedInMetadata() throws {
        let file = try register(
            kind: .files,
            items: [
                PasteboardItemSnapshot(representations: [
                    rep(PasteboardTypeName.fileURL, "file:///tmp/gone.pdf")
                ])
            ],
            text: "/tmp/gone.pdf"
        )
        let missing = RegisterCardMetadata.make(
            for: file,
            plainTextModifierGlyph: "⇧",
            missingFileNames: ["gone.pdf"]
        )
        #expect(missing.kindLabel == "Missing File")
        #expect(missing.symbolName == "questionmark.text.page")
        #expect(missing.plainTextModifierGlyph == "⇧")
        #expect(missing.footerText == "1 file")
    }
}
