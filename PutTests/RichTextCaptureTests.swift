import AppKit
import Foundation
import Testing

@testable import Put

@MainActor
struct RichTextCaptureTests {
    private func styledAttributedString(_ text: String) -> NSAttributedString {
        NSAttributedString(
            string: text,
            attributes: [
                .font: NSFont.boldSystemFont(ofSize: 15),
                .foregroundColor: NSColor.systemBlue,
            ]
        )
    }

    private func richSnapshot(
        plain: String? = "Hello rich",
        rtf: Data,
        html: Data? = nil,
        extra: [PasteboardRepresentationSnapshot] = []
    ) -> PasteboardSnapshot {
        var representations: [PasteboardRepresentationSnapshot] = []
        if let html {
            representations.append(.init(type: PasteboardTypeName.html, data: html))
        }
        representations.append(.init(type: PasteboardTypeName.rtf, data: rtf))
        if let plain {
            representations.append(
                .init(type: PasteboardTypeName.utf8PlainText, data: Data(plain.utf8))
            )
        }
        representations.append(contentsOf: extra)
        return PasteboardSnapshot(items: [
            PasteboardItemSnapshot(representations: representations)
        ])
    }

    @Test func richCaptureStoresAttributedRTFHTMLAndPlainFallbackWithFidelity() async throws {
        let attributed = styledAttributedString("Hello rich")
        let rtf = try #require(RichTextCodec.encode(attributed, type: .rtf))
        let html = try #require(RichTextCodec.encode(attributed, type: .html))
        let harness = try CaptureHarness()
        harness.pasteboard.provide(richSnapshot(rtf: rtf, html: html))

        let outcome = await harness.monitor.pollOnce()
        let registerID = try #require(outcome?.registerID)
        let register = try #require(try harness.store.register(id: registerID))
        #expect(register.kind == .richText)
        #expect(register.text == "Hello rich")
        #expect(register.isSyncEligible)
        #expect(register.isProjectionEligible)

        let captured = try #require(register.capturedSnapshot)
        let item = try #require(captured.items.first)
        let rich = try #require(item.richText)
        #expect(rich.rtfData == rtf)
        #expect(rich.htmlData == html)
        #expect(rich.plainText == "Hello rich")
        #expect(!rich.hasInlineAttachments)
        #expect(rich.attributedStringData != nil)
        let decoded = try #require(rich.decodedAttributedString)
        #expect(decoded.string == "Hello rich")
        let font = try #require(decoded.attribute(.font, at: 0, effectiveRange: nil) as? NSFont)
        #expect(font.fontDescriptor.symbolicTraits.contains(.bold))
        let color = try #require(
            decoded.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor
        )
        #expect((color.usingColorSpace(.deviceRGB)?.blueComponent ?? 0) > 0.7)
        #expect(item.representations.map(\.type).contains(PasteboardTypeName.rtf))
        #expect(try harness.store.projectionSnapshot().registers.count == 1)
    }

    @Test func richCaptureSynthesizesPlainFallbackWhenNoPlainRepresentationExists() async throws {
        let attributed = styledAttributedString("Fallback only")
        let rtf = try #require(RichTextCodec.encode(attributed, type: .rtf))
        let harness = try CaptureHarness()
        harness.pasteboard.provide(richSnapshot(plain: nil, rtf: rtf))

        let registerID = try #require((await harness.monitor.pollOnce())?.registerID)
        let register = try #require(try harness.store.register(id: registerID))
        #expect(register.kind == .richText)
        #expect(register.text == "Fallback only")
        let rich = try #require(register.capturedSnapshot?.items.first?.richText)
        #expect(rich.plainText == "Fallback only")
        #expect(rich.rtfData == rtf)
        #expect(rich.htmlData != nil)
    }

    @Test func inlineAttachmentStaysInRegisterMarksLocalOnlyAndExcludesProjection() async throws {
        let wrapper = FileWrapper(regularFileWithContents: Data("embedded bytes".utf8))
        wrapper.preferredFilename = "note.txt"
        let attachment = NSTextAttachment(fileWrapper: wrapper)
        let attributed = NSMutableAttributedString(string: "See ")
        attributed.append(
            NSAttributedString(string: "\u{FFFC}", attributes: [.attachment: attachment])
        )
        let rtfd = try #require(RichTextCodec.encode(attributed, type: .rtfd))
        let snapshot = PasteboardSnapshot(items: [
            PasteboardItemSnapshot(representations: [
                PasteboardRepresentationSnapshot(
                    type: PasteboardTypeName.rtfd,
                    data: rtfd
                ),
                PasteboardRepresentationSnapshot(
                    type: PasteboardTypeName.utf8PlainText,
                    data: Data("See \u{FFFC}".utf8)
                ),
            ])
        ])
        let harness = try CaptureHarness()
        harness.pasteboard.provide(snapshot)

        let registerID = try #require((await harness.monitor.pollOnce())?.registerID)
        let register = try #require(try harness.store.register(id: registerID))
        #expect(register.kind == .richText)
        #expect(!register.isSyncEligible)
        #expect(!register.isProjectionEligible)
        #expect(try harness.store.projectionSnapshot().registers.isEmpty)
        let rich = try #require(register.capturedSnapshot?.items.first?.richText)
        #expect(rich.hasInlineAttachments)
        #expect(
            rich.decodedAttributedString.map {
                RichTextCodec.containsInlineAttachments(in: $0)
            } == true)
        #expect(register.capturedSnapshot?.items.first?.representations.first?.data == rtfd)
    }

    @Test func attachmentDetectorIgnoresPlainAttributedStrings() throws {
        let plain = NSAttributedString(string: "No attachment")
        #expect(!RichTextCodec.containsInlineAttachments(in: plain))
        let attachment = NSTextAttachment()
        attachment.attachmentCell = NSTextAttachmentCell(
            imageCell: NSImage(size: NSSize(width: 2, height: 2))
        )
        let withImage = NSMutableAttributedString(string: "pic ")
        withImage.append(
            NSAttributedString(string: "\u{FFFC}", attributes: [.attachment: attachment])
        )
        #expect(RichTextCodec.containsInlineAttachments(in: withImage))
    }
}
