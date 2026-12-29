import AppKit
import Foundation
import Testing

@testable import Put

@MainActor
struct KindClassificationTests {
    private func item(_ representations: [(String, Data)]) -> PasteboardItemSnapshot {
        PasteboardItemSnapshot(
            representations: representations.map {
                PasteboardRepresentationSnapshot(type: $0.0, data: $0.1)
            }
        )
    }

    private func item(_ type: String, _ string: String) -> PasteboardItemSnapshot {
        item([(type, Data(string.utf8))])
    }

    @Test func classifiesEachKindWithDeterministicPrecedence() {
        let file = item(PasteboardTypeName.fileURL, "file:///tmp/archive.zip")
        #expect(RegisterKindClassifier.kind(for: file) == .files)

        let url = item(PasteboardTypeName.url, "https://example.com/path")
        #expect(RegisterKindClassifier.kind(for: url) == .link)
        let legacyURL = item(PasteboardTypeName.legacyURL, "https://example.com")
        #expect(RegisterKindClassifier.kind(for: legacyURL) == .link)

        let rich = item([
            (PasteboardTypeName.rtf, Data("rtf".utf8)),
            (PasteboardTypeName.utf8PlainText, Data("rich".utf8)),
        ])
        #expect(RegisterKindClassifier.kind(for: rich) == .richText)

        for imageType in [
            PasteboardTypeName.png, PasteboardTypeName.tiff, PasteboardTypeName.jpeg,
            PasteboardTypeName.legacyImage,
        ] {
            let image = item(imageType, "bytes")
            #expect(RegisterKindClassifier.kind(for: image) == .image)
        }

        let text = item(PasteboardTypeName.utf8PlainText, "hello")
        #expect(RegisterKindClassifier.kind(for: text) == .text)
    }

    @Test func linkWinsWhenURLAndRichTextRepresentationsCoexist() {
        let combined = item([
            (PasteboardTypeName.rtf, Data("rtf".utf8)),
            (PasteboardTypeName.html, Data("<b>https://example.com</b>".utf8)),
            (PasteboardTypeName.url, Data("https://example.com".utf8)),
            (PasteboardTypeName.utf8PlainText, Data("https://example.com".utf8)),
        ])
        #expect(RegisterKindClassifier.kind(for: combined) == .link)
        #expect(combined.projectedPlainText == "https://example.com")
    }

    @Test func linkFromTrimmedTextRequiresExactlyOneAbsoluteURLWithScheme() {
        #expect(
            RegisterKindClassifier.kind(
                for: item(PasteboardTypeName.utf8PlainText, "  https://example.com/a?b=1 \n")
            ) == .link
        )
        let extraText = item(
            PasteboardTypeName.utf8PlainText,
            "see https://example.com for details"
        )
        #expect(RegisterKindClassifier.kind(for: extraText) == .text)
        let noScheme = item(PasteboardTypeName.utf8PlainText, "example.com/path")
        #expect(RegisterKindClassifier.kind(for: noScheme) == .text)
        let bareScheme = item(PasteboardTypeName.utf8PlainText, "https://")
        #expect(RegisterKindClassifier.kind(for: bareScheme) == .text)
    }

    @Test func unsupportedOnlyIsIgnoredButMixedSupportedPreservesOpaqueRepresentations()
        async throws
    {
        let harness = try CaptureHarness()
        let unsupported = PasteboardSnapshot(items: [
            item([
                ("public.color", Data([1, 2, 3])),
                ("com.example.custom-uti", Data([4, 5, 6])),
            ])
        ])
        harness.pasteboard.provide(unsupported)
        #expect(await harness.monitor.pollOnce() == .skipped(.unsupported))
        #expect(try harness.store.registers().isEmpty)

        let mixed = PasteboardSnapshot(items: [
            item([
                (PasteboardTypeName.utf8PlainText, Data("visible".utf8)),
                ("com.example.custom-uti", Data([9, 8, 7])),
            ])
        ])
        harness.pasteboard.provide(mixed)
        let registerID = try #require((await harness.monitor.pollOnce())?.registerID)
        let register = try #require(try harness.store.register(id: registerID))
        #expect(register.kind == .text)
        #expect(register.text == "visible")
        #expect(register.capturedSnapshot?.containsType("com.example.custom-uti") == true)
    }

    @Test func mixedMultiItemSnapshotUsesFirstItemsKindAndMarksLocalOnly() async throws {
        let textFirst = PasteboardSnapshot(items: [
            item(PasteboardTypeName.utf8PlainText, "caption"),
            item(PasteboardTypeName.png, "image-bytes"),
        ])
        #expect(RegisterKindClassifier.kind(for: textFirst) == .text)
        let imageFirst = PasteboardSnapshot(items: [
            item(PasteboardTypeName.png, "image-bytes"),
            item(PasteboardTypeName.utf8PlainText, "caption"),
        ])
        #expect(RegisterKindClassifier.kind(for: imageFirst) == .image)
        #expect(imageFirst.containsLocalOnlyContent)
        #expect(imageFirst.allItemsAreImages == false)
        #expect(imageFirst.imageCount == 1)
        #expect(textFirst.fileCount == 0)
    }

    @Test func imageOnlyCaptureIsAcceptedAsLocalOnlyWithoutPlainText() async throws {
        let harness = try CaptureHarness()
        let imageBytes = Data([0x89, 0x50, 0x4E, 0x47])
        let snapshot = PasteboardSnapshot(items: [
            item(PasteboardTypeName.png, "ignored")
        ])
        var mutable = snapshot
        mutable.items[0].representations[0].data = imageBytes
        harness.pasteboard.provide(mutable)

        let registerID = try #require((await harness.monitor.pollOnce())?.registerID)
        let register = try #require(try harness.store.register(id: registerID))
        #expect(register.kind == .image)
        #expect(register.text == nil)
        #expect(!register.isSyncEligible)
        #expect(register.capturedSnapshot?.items.first?.representations.first?.data == imageBytes)
        #expect(try harness.store.projectionSnapshot().registers.isEmpty)
    }
}
