import AppKit
import Foundation
import Testing

@testable import Put

extension CommitPlanPreparationTests {
	@Test
	func plannerPreparesEquivalentSendablePlansForEveryKindAndPlainProjection()
		async throws
	{
		let textSnapshot = PasteboardSnapshot.plainText("Hello")
		let richSnapshot = PasteboardSnapshot(items: [
			PasteboardItemSnapshot(representations: [
				PasteboardRepresentationSnapshot(
					type: PasteboardTypeName.rtf,
					data: Data("rtf".utf8)
				),
				PasteboardRepresentationSnapshot(
					type: PasteboardTypeName.utf8PlainText,
					data: Data("Hello rich".utf8)
				),
				PasteboardRepresentationSnapshot(
					type: PasteboardTypeName.html,
					data: Data("<b>Hello rich</b>".utf8)
				),
			])
		])
		let linkSnapshot = PasteboardSnapshot(items: [
			PasteboardItemSnapshot(representations: [
				PasteboardRepresentationSnapshot(
					type: PasteboardTypeName.url,
					data: Data("https://example.com/a".utf8)
				),
				PasteboardRepresentationSnapshot(
					type: PasteboardTypeName.utf8PlainText,
					data: Data("https://example.com/a".utf8)
				),
			])
		])
		let imageSnapshot = PasteboardSnapshot(items: [
			PasteboardItemSnapshot(representations: [
				PasteboardRepresentationSnapshot(
					type: PasteboardTypeName.png,
					data: Data([0x89, 0x50, 0x4e, 0x47])
				)
			])
		])
		let fileSnapshot = PasteboardSnapshot(items: [
			PasteboardItemSnapshot(representations: [
				PasteboardRepresentationSnapshot(
					type: PasteboardTypeName.fileURL,
					data: Data("file:///tmp/report.pdf".utf8)
				),
				PasteboardRepresentationSnapshot(
					type: PasteboardTypeName.utf8PlainText,
					data: Data("report.pdf".utf8)
				),
			])
		])
		let mixedSnapshot = PasteboardSnapshot(items: [
			PasteboardItemSnapshot(representations: [
				PasteboardRepresentationSnapshot(
					type: PasteboardTypeName.utf8PlainText,
					data: Data("first".utf8)
				),
				PasteboardRepresentationSnapshot(
					type: "com.example.opaque",
					data: Data([1, 2, 3])
				),
			]),
			PasteboardItemSnapshot(representations: [
				PasteboardRepresentationSnapshot(
					type: PasteboardTypeName.png,
					data: Data([0x89, 0x50])
				),
				PasteboardRepresentationSnapshot(
					type: PasteboardTypeName.utf8PlainText,
					data: Data("second".utf8)
				),
			]),
		])

		let cases: [(RegisterKind, PasteboardSnapshot, String, String?)] = [
			(.text, textSnapshot, "Hello", "Hello"),
			(.richText, richSnapshot, "Hello rich", "Hello rich"),
			(
				.link, linkSnapshot, "https://example.com/a",
				"https://example.com/a"
			),
			(.image, imageSnapshot, "Image", nil),
			(.files, fileSnapshot, "/tmp/report.pdf", "/tmp/report.pdf"),
			(.text, mixedSnapshot, "first\nsecond", "first\nsecond"),
		]

		for (kind, snapshot, text, projection) in cases {
			let register = try register(
				kind: kind,
				snapshot: snapshot,
				text: text
			)

			let full = requireSendable(
				try #require(await CommitPlanner.plan(for: register))
			)
			#expect(
				full
					== CommitPlan(
						registerID: register.id,
						pasteboardSnapshot: snapshot,
						isPlainTextOnly: false,
						action: .copyOnly(.copyOnly)
					)
			)

			let plain = requireSendable(
				try #require(
					await CommitPlanner.plan(for: register, plainTextOnly: true)
				)
			)
			if let projection {
				#expect(plain.pasteboardSnapshot == .plainText(projection))
				#expect(plain.isPlainTextOnly)
			} else {
				#expect(plain.pasteboardSnapshot == snapshot)
				#expect(!plain.isPlainTextOnly)
			}
			#expect(plain.registerID == register.id)
			#expect(plain.action == .copyOnly(.copyOnly))
		}

		let legacy = try register(kind: .text, snapshot: nil, text: "Legacy")
		let legacyPlan = try #require(
			await CommitPlanner.plan(for: legacy, plainTextOnly: true)
		)
		#expect(legacyPlan.pasteboardSnapshot == .plainText("Legacy"))
		#expect(legacyPlan.isPlainTextOnly)
		#expect(legacyPlan.action == .copyOnly(.copyOnly))
	}
}
