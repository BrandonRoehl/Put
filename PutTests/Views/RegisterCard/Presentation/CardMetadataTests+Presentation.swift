import AppKit
import Foundation
import Testing

@testable import Put

extension CardMetadataTests {
	@Test func cancellablePresentationBuildHonorsCancellation() async throws {
		let register = try register(
			kind: .text,
			items: [
				PasteboardItemSnapshot(representations: [
					rep(PasteboardTypeName.utf8PlainText, "Hello")
				])
			],
			text: "Hello"
		)
		let task = Task {
			while !Task.isCancelled {
				await Task.yield()
			}
			return try RegisterCardPresentationBuilder.makeCancellable(
				register: register,
				missingReferences: []
			)
		}
		task.cancel()
		let result = await task.result
		switch result {
		case .success:
			Issue.record("Expected cancellation to stop presentation building")
		case .failure(let error):
			#expect(error is CancellationError)
		}
	}

	@Test func previewItemsKeepEveryMixedKindInOrderWithDecodedRichText() throws
	{
		let richData = try #require(
			RichTextCodec.encode(
				NSAttributedString(string: "Rich body"),
				type: .rtf
			)
		)
		let register = try register(
			kind: .text,
			items: [
				PasteboardItemSnapshot(representations: [
					rep(PasteboardTypeName.utf8PlainText, "Plain text")
				]),
				PasteboardItemSnapshot(representations: [
					PasteboardRepresentationSnapshot(
						type: PasteboardTypeName.rtf,
						data: richData
					)
				]),
				PasteboardItemSnapshot(representations: [
					rep(PasteboardTypeName.url, "https://example.com/a")
				]),
				PasteboardItemSnapshot(representations: [
					rep(PasteboardTypeName.png, "image-bytes")
				]),
				PasteboardItemSnapshot(representations: [
					rep(PasteboardTypeName.fileURL, "file:///tmp/report.pdf")
				]),
			],
			text: "Plain text"
		)
		let loaded = RegisterCardPresentationBuilder.make(
			register: register,
			missingReferences: []
		)
		let items = loaded.presentation.previewItems
		#expect(items.count == 5)

		if case .text(let text) = items[0] {
			#expect(text == "Plain text")
		} else {
			Issue.record("Expected text preview item first")
		}
		if case .richText(let attributed, let plainText) = items[1] {
			#expect(String(attributed.characters).contains("Rich"))
			#expect(plainText == "Rich body")
		} else {
			Issue.record("Expected rich text preview item second")
		}
		if case .link(let urlText) = items[2] {
			#expect(urlText == "https://example.com/a")
		} else {
			Issue.record("Expected link preview item third")
		}
		if case .image(let data) = items[3] {
			#expect(data == Data("image-bytes".utf8))
		} else {
			Issue.record("Expected image preview item fourth")
		}
		if case .file(let name, let isZip, let isMissing, _) = items[4] {
			#expect(name == "report.pdf")
			#expect(!isZip)
			#expect(!isMissing)
		} else {
			Issue.record("Expected file preview item fifth")
		}
	}
}
