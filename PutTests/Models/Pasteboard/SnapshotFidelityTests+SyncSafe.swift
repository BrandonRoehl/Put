import AppKit
import Foundation
import Testing

@testable import Put

extension SnapshotFidelityTests {
	@Test func syncSafeFiltersFileImageAttachmentAndOpaqueRepresentations()
		throws
	{
		let plain = Data("hello".utf8)
		let rtf = Data("{\\rtf1\\ansi Hello}".utf8)
		let html = Data("<b>Hello</b>".utf8)
		let wrapper = FileWrapper(
			regularFileWithContents: Data("embedded".utf8)
		)
		wrapper.preferredFilename = "note.txt"
		let attachment = NSTextAttachment(fileWrapper: wrapper)
		let attributed = NSMutableAttributedString(string: "See ")
		attributed.append(
			NSAttributedString(
				string: "\u{FFFC}",
				attributes: [.attachment: attachment]
			)
		)
		let rtfd = try #require(RichTextCodec.encode(attributed, type: .rtfd))
		let snapshot = PasteboardSnapshot(items: [
			PasteboardItemSnapshot(representations: [
				PasteboardRepresentationSnapshot(
					type: PasteboardTypeName.url,
					data: Data("https://example.com".utf8)
				),
				PasteboardRepresentationSnapshot(
					type: PasteboardTypeName.utf8PlainText,
					data: plain
				),
				PasteboardRepresentationSnapshot(
					type: "com.example.opaque",
					data: Data([1])
				),
			]),
			PasteboardItemSnapshot(representations: [
				PasteboardRepresentationSnapshot(
					type: PasteboardTypeName.rtf,
					data: rtf
				),
				PasteboardRepresentationSnapshot(
					type: PasteboardTypeName.html,
					data: html
				),
			]),
			PasteboardItemSnapshot(representations: [
				PasteboardRepresentationSnapshot(
					type: PasteboardTypeName.fileURL,
					data: Data("file:///tmp/a".utf8)
				),
				PasteboardRepresentationSnapshot(
					type: PasteboardTypeName.utf8PlainText,
					data: Data("file".utf8)
				),
			]),
			PasteboardItemSnapshot(representations: [
				PasteboardRepresentationSnapshot(
					type: PasteboardTypeName.png,
					data: Data([0x89, 0x50, 0x4E, 0x47])
				),
				PasteboardRepresentationSnapshot(
					type: PasteboardTypeName.utf8PlainText,
					data: Data("image".utf8)
				),
			]),
			PasteboardItemSnapshot(representations: [
				PasteboardRepresentationSnapshot(
					type: PasteboardTypeName.rtfd,
					data: rtfd
				),
				PasteboardRepresentationSnapshot(
					type: PasteboardTypeName.utf8PlainText,
					data: Data("See \u{FFFC}".utf8)
				),
			]),
		])

		let safe = try #require(snapshot.syncSafe)
		#expect(safe.items.count == 2)
		#expect(
			safe.items[0].representations.map(\.type) == [
				PasteboardTypeName.url, PasteboardTypeName.utf8PlainText,
			]
		)
		#expect(
			safe.items[1].representations.map(\.type) == [
				PasteboardTypeName.rtf, PasteboardTypeName.html,
			]
		)
		#expect(!safe.containsType(PasteboardTypeName.fileURL))
		#expect(!safe.containsType(PasteboardTypeName.png))
		#expect(!safe.containsType(PasteboardTypeName.rtfd))
		#expect(!safe.containsType("com.example.opaque"))
	}

	@Test func syncSafeDropsItemWithInlineAttachmentFlag() throws {
		let item = PasteboardItemSnapshot(
			representations: [
				PasteboardRepresentationSnapshot(
					type: PasteboardTypeName.utf8PlainText,
					data: Data("safe text".utf8)
				)
			],
			richText: RichTextSnapshot(
				plainText: "embedded",
				hasInlineAttachments: true
			)
		)
		#expect(PasteboardSnapshot(items: [item]).syncSafe == nil)
	}
}
