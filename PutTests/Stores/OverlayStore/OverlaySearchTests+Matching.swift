import Foundation
import Testing

@testable import Put

extension OverlaySearchTests {
	@Test func searchMatchesTextRichLinkFilesSourceAppAndIgnoresImageBytes()
		async throws
	{
		let store = try makeStore()

		let text = try save(
			textRegister("Café Notes", time: 7, sourceApp: "Notes"),
			in: store
		)
		let richData = try #require(
			RichTextCodec.encode(
				NSAttributedString(string: "Résumé rich"),
				type: .rtf
			)
		)
		let richSnapshot = PasteboardSnapshot(items: [
			PasteboardItemSnapshot(representations: [
				rep(PasteboardTypeName.rtf, richData)
			])
		])
		let rich = try save(
			RegisterSnapshot(
				id: UUID(),
				registerBinID: historyID,
				kind: .richText,
				snapshotPayload: try JSONEncoder().encode(richSnapshot),
				isSyncEligible: true,
				captureTime: base.addingTimeInterval(6),
				entryTime: base.addingTimeInterval(6),
				updatedAt: base.addingTimeInterval(6)
			),
			in: store
		)
		let linkSnapshot = PasteboardSnapshot(items: [
			PasteboardItemSnapshot(representations: [
				rep(
					PasteboardTypeName.url,
					"https://example.com/Unique-Path?x=1"
				)
			])
		])
		let link = try save(
			RegisterSnapshot(
				id: UUID(),
				registerBinID: historyID,
				kind: .link,
				snapshotPayload: try JSONEncoder().encode(linkSnapshot),
				isSyncEligible: true,
				captureTime: base.addingTimeInterval(5),
				entryTime: base.addingTimeInterval(5),
				updatedAt: base.addingTimeInterval(5)
			),
			in: store
		)

		let referencedMetadata = LocalRegisterMetadata(
			storageMode: .reference,
			files: [
				FileReferenceMetadata(
					itemIndex: 0,
					representationIndex: 0,
					elementIndex: 0,
					displayName: "Référencé Doc.pdf",
					originalPath: "/tmp/Referenced Doc.pdf",
					kind: .securityScopedBookmark(Data())
				)
			]
		)
		let referenced = try save(
			RegisterSnapshot(
				id: UUID(),
				registerBinID: historyID,
				kind: .files,
				localMetadataPayload: try JSONEncoder().encode(
					referencedMetadata
				),
				isSyncEligible: false,
				captureTime: base.addingTimeInterval(4),
				entryTime: base.addingTimeInterval(4),
				updatedAt: base.addingTimeInterval(4)
			),
			in: store
		)
		let copiedMetadata = LocalRegisterMetadata(
			storageMode: .storeCopies,
			files: [
				FileReferenceMetadata(
					itemIndex: 0,
					representationIndex: 0,
					elementIndex: 0,
					displayName: "Copied Réport.txt",
					originalPath: "/original/Copied Report.txt",
					kind: .managedCopy(relativePath: "copied.txt"),
					managedByteCount: 10
				)
			]
		)
		let copied = try save(
			RegisterSnapshot(
				id: UUID(),
				registerBinID: historyID,
				kind: .files,
				localMetadataPayload: try JSONEncoder().encode(copiedMetadata),
				isSyncEligible: false,
				captureTime: base.addingTimeInterval(3),
				entryTime: base.addingTimeInterval(3),
				updatedAt: base.addingTimeInterval(3)
			),
			in: store
		)
		let snapshotNamedFile = try save(
			RegisterSnapshot(
				id: UUID(),
				registerBinID: historyID,
				kind: .files,
				snapshotPayload: try JSONEncoder().encode(
					PasteboardSnapshot(items: [
						PasteboardItemSnapshot(representations: [
							rep(
								PasteboardTypeName.fileURL,
								"file:///tmp/Snapshot%20Fallback.txt"
							)
						])
					])
				),
				isSyncEligible: false,
				captureTime: base.addingTimeInterval(2),
				entryTime: base.addingTimeInterval(2),
				updatedAt: base.addingTimeInterval(2)
			),
			in: store
		)
		let sourceApp = try save(
			textRegister("Unrelated body", time: 1, sourceApp: "Safari"),
			in: store
		)
		let image = try save(
			RegisterSnapshot(
				id: UUID(),
				registerBinID: historyID,
				kind: .image,
				snapshotPayload: try JSONEncoder().encode(
					PasteboardSnapshot(items: [
						PasteboardItemSnapshot(representations: [
							rep(PasteboardTypeName.png, "HiddenOcrText")
						])
					])
				),
				isSyncEligible: false,
				captureTime: base,
				entryTime: base,
				updatedAt: base
			),
			in: store
		)

		let overlay = makeOverlay(store: store)
		await overlay.presentForTesting()

		func visibleIDs(for query: String) async -> [UUID] {
			await overlay.updateSearchForTesting(query)
			return overlay.visibleRegisters.map(\.id)
		}

		#expect(await visibleIDs(for: "CAFE") == [text.id])
		#expect(await visibleIDs(for: "resume") == [rich.id])
		#expect(await visibleIDs(for: "unique-path") == [link.id])
		#expect(await visibleIDs(for: "reference doc") == [referenced.id])
		#expect(await visibleIDs(for: "copied report") == [copied.id])
		#expect(
			await visibleIDs(for: "snapshot fallback") == [snapshotNamedFile.id]
		)
		#expect(await visibleIDs(for: "safari") == [sourceApp.id])
		#expect(await visibleIDs(for: "hiddenocrtext").isEmpty)
		#expect(!image.matchesSearch("hidden"))
		#expect(overlay.emptyState == .noSearchResults)
	}
}
