import AppKit
import Foundation
import Testing

@testable import Put

extension CaptureAdmissionIntegrationTests {
	@Test func newMultibyteCaptureFitsExactCapAndRejectsOneByteOverAtomically()
		async throws
	{
		let text = "Multibyte 😀 café 第二行"
		let app = SourceApp(
			bundleID: "com.example.Multibyte",
			name: "应用程式 👩‍💻"
		)
		let expected = try ByteCapTestSupport.plainTextExpected(
			text: text,
			bundleID: app.bundleID ?? "",
			sourceName: app.name ?? ""
		)

		let exact = try CaptureHarness(byteCap: expected.bytes)
		let captured = await exact.copy(text, at: base, app: app)
		let registerID = try #require(captured?.registerID)
		let persisted = try #require(try exact.store.register(id: registerID))
		#expect(persisted.searchableText == expected.search)
		#expect(
			try #require(try exact.store.fetchRegister(id: registerID))?
				.searchableText == expected.search
		)
		#expect(
			ByteCapTestSupport.totalBytes(
				for: persisted,
				searchableText: expected.search
			) == expected.bytes
		)
		#expect(
			RegisterByteAccounting.persistedBytes(for: persisted)
				== expected.bytes
		)

		let over = try CaptureHarness(byteCap: expected.bytes - 1)
		let old = try #require(
			(await over.copy("old", at: base, app: app))?.registerID
		)
		let newest = try #require(
			(await over.copy("newest", at: base.addingTimeInterval(1), app: app))?
				.registerID
		)
		let before = try StorageFixtures.persistedRegisters(of: over.store)
		try over.store.setSetting("1", forKey: HistoryCapacity.settingKey)
		let rejected = await over.copy(
			text,
			at: base.addingTimeInterval(2),
			app: app
		)
		#expect(rejected == .skipped(.tooLarge))
		#expect(
			try StorageFixtures.persistedRegisters(of: over.store) == before
		)
		#expect(try over.store.register(id: old) != nil)
		#expect(try over.store.register(id: newest) != nil)
		#expect(
			over.notices.specs.map(\.message) == [CaptureNotice.tooLargeMessage]
		)
	}

	@Test func richOpaqueCaptureCountsDerivedSearchAtExactCap() async throws {
		let attributed = NSAttributedString(
			string: "Rich 😀 café",
			attributes: [
				.font: NSFont.boldSystemFont(ofSize: 14),
				.foregroundColor: NSColor.systemBlue,
			]
		)
		let rtf = try #require(RichTextCodec.encode(attributed, type: .rtf))
		let html = try #require(RichTextCodec.encode(attributed, type: .html))
		let raw = PasteboardSnapshot(items: [
			PasteboardItemSnapshot(representations: [
				PasteboardRepresentationSnapshot(
					type: PasteboardTypeName.rtf,
					data: rtf
				),
				PasteboardRepresentationSnapshot(
					type: PasteboardTypeName.html,
					data: html
				),
				PasteboardRepresentationSnapshot(
					type: PasteboardTypeName.utf8PlainText,
					data: Data("Rich 😀 café".utf8)
				),
				PasteboardRepresentationSnapshot(
					type: "com.example.opaque",
					data: Data(repeating: 0xA5, count: 48)
				),
			])
		])
		let enriched = raw.enrichingRichText()
		let payload = try JSONEncoder().encode(enriched)
		let plainText = try #require(enriched.plainTextProjection)
		let app = SourceApp(
			bundleID: "com.example.Rich",
			name: "笔记 Café"
		)
		let sourceName = try #require(app.name)
		let bundleID = try #require(app.bundleID)
		let search = "\(plainText)\n\(sourceName)"
		let expected =
			payload.count + plainText.utf8.count + "richText".utf8.count
			+ bundleID.utf8.count + sourceName.utf8.count
			+ search.utf8.count

		let exact = try CaptureHarness(byteCap: expected)
		let captured = await exact.copySnapshot(raw, app: app)
		let id = try #require(captured?.registerID)
		let persisted = try #require(try exact.store.register(id: id))
		#expect(persisted.kind == .richText)
		#expect(persisted.searchableText == search)
		#expect(
			ByteCapTestSupport.totalBytes(
				for: persisted,
				searchableText: search
			) == expected
		)
		#expect(
			RegisterByteAccounting.persistedBytes(for: persisted) == expected
		)

		let over = try CaptureHarness(byteCap: expected - 1)
		let rejected = await over.copySnapshot(raw, app: app)
		#expect(rejected == .skipped(.tooLarge))
		#expect(try over.store.registers().isEmpty)
	}
}
