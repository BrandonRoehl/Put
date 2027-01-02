import AppKit
import Foundation
import Testing

@testable import Put

struct PlainProjectionCommitTests {
	func rep(_ type: String, _ data: Data)
		-> PasteboardRepresentationSnapshot
	{
		PasteboardRepresentationSnapshot(type: type, data: data)
	}

	func rep(_ type: String, _ string: String)
		-> PasteboardRepresentationSnapshot
	{
		rep(type, Data(string.utf8))
	}

	func register(
		kind: RegisterKind = .text,
		snapshot: PasteboardSnapshot?,
		text: String?
	) throws -> RegisterSnapshot {
		RegisterSnapshot(
			id: UUID(),
			registerBinID: RegisterBinIdentifiers.clipboardHistory,
			kind: kind,
			text: text,
			snapshotPayload: try snapshot.map { try JSONEncoder().encode($0) },
			isSyncEligible: kind.supportsSync,
			captureTime: CaptureTestSupport.baseTime,
			entryTime: CaptureTestSupport.baseTime,
			updatedAt: CaptureTestSupport.baseTime
		)
	}
	@Test func plainProjectionUsesFilePathNonFileURLTextFallbackAndOrder() {
		let snapshot = PasteboardSnapshot(items: [
			PasteboardItemSnapshot(representations: [
				rep(PasteboardTypeName.fileURL, "file:///tmp/My%20File.txt"),
				rep(PasteboardTypeName.utf8PlainText, "ignored path text"),
			]),
			PasteboardItemSnapshot(representations: [
				rep(PasteboardTypeName.url, "https://example.com/a?b=1"),
				rep(PasteboardTypeName.utf8PlainText, "ignored url text"),
			]),
			PasteboardItemSnapshot(representations: [
				rep(PasteboardTypeName.png, "image")
			]),
			PasteboardItemSnapshot(representations: [
				rep(PasteboardTypeName.utf8PlainText, "plain fallback")
			]),
		])
		#expect(
			snapshot.plainTextProjection
				== "/tmp/My File.txt\nhttps://example.com/a?b=1\nplain fallback"
		)
	}

	@Test
	func plainProjectionUsesRichTextFallbackWhenNoPlainRepresentationExists()
		throws
	{
		let attributed = NSAttributedString(string: "rich fallback")
		let rtf = try #require(RichTextCodec.encode(attributed, type: .rtf))
		let snapshot = PasteboardSnapshot(items: [
			PasteboardItemSnapshot(representations: [
				rep(PasteboardTypeName.rtf, rtf)
			])
		])
		#expect(snapshot.plainTextProjection == "rich fallback")
	}
}
