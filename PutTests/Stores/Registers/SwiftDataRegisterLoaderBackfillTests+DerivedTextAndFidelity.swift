import Foundation
import SwiftData
import Testing

@testable import Put

extension SwiftDataRegisterLoaderBackfillTests {
	@Test
	func
		derivedSearchableTextUsesOneDecodedSnapshotAndMetadataWithoutReDecoding()
		throws
	{
		let captured = PasteboardSnapshot(items: [
			PasteboardItemSnapshot(representations: [
				PasteboardRepresentationSnapshot(
					type: PasteboardTypeName.url,
					data: Data("https://example.com/Decoded-Path".utf8)
				),
				PasteboardRepresentationSnapshot(
					type: PasteboardTypeName.utf8PlainText,
					data: Data("Plain Fallback".utf8)
				),
			])
		])
		let metadata = LocalRegisterMetadata(
			storageMode: .reference,
			files: [
				FileReferenceMetadata(
					itemIndex: 0,
					representationIndex: 0,
					elementIndex: 0,
					displayName: "Résumé Decoded.pdf",
					originalPath: "/tmp/Resume Decoded.pdf",
					kind: .securityScopedBookmark(Data())
				)
			]
		)
		let register = RegisterSnapshot(
			id: UUID(),
			registerBinID: historyID,
			kind: .files,
			text: "Register Body",
			sourceAppName: "Notes",
			snapshotPayload: Data("not valid json".utf8),
			localMetadataPayload: Data("not valid json".utf8),
			isSyncEligible: false,
			captureTime: base,
			entryTime: base,
			updatedAt: base
		)

		let derived = register.searchableText(
			capturedSnapshot: captured,
			localMetadata: metadata
		)
		#expect(derived.contains("Register Body"))
		#expect(derived.contains("Résumé Decoded.pdf"))
		#expect(derived.contains("Notes"))
		#expect(derived.contains("https://example.com/Decoded-Path"))
		#expect(derived.contains("Plain Fallback"))

		let valid = RegisterSnapshot(
			id: UUID(),
			registerBinID: historyID,
			kind: .files,
			text: "Register Body",
			sourceAppName: "Notes",
			snapshotPayload: try JSONEncoder().encode(captured),
			localMetadataPayload: try JSONEncoder().encode(metadata),
			isSyncEligible: false,
			captureTime: base,
			entryTime: base,
			updatedAt: base
		)
		#expect(valid.searchableText == derived)
	}

	@Test func backfillPreservesUnfetchedRegisterFieldsAndSnapshotFidelity()
		async throws
	{
		let store = try makeStore()
		let id = UUID()
		let snapshotData = try JSONEncoder().encode(
			PasteboardSnapshot.plainText("Preserved Body")
		)
		let localPayload = Data([0x01, 0x02, 0x03, 0x04])
		let metadata = LocalRegisterMetadata(
			storageMode: .storeCopies,
			files: [
				FileReferenceMetadata(
					itemIndex: 0,
					representationIndex: 0,
					elementIndex: 0,
					displayName: "Preserved File.txt",
					originalPath: "/tmp/Preserved File.txt",
					kind: .managedCopy(relativePath: "preserved.txt"),
					managedByteCount: 4
				)
			]
		)
		let metadataData = try JSONEncoder().encode(metadata)
		store.context.insert(
			Register(
				id: id,
				registerBinID: historyID,
				kindRawValue: RegisterKind.files.rawValue,
				text: "Preserved Body",
				sourceAppBundleID: "com.example.App",
				sourceAppName: "Preserved App",
				snapshotPayload: snapshotData,
				localPayload: localPayload,
				localMetadataPayload: metadataData,
				searchableText: nil,
				isSyncEligible: false,
				captureTime: base.addingTimeInterval(2),
				entryTime: base.addingTimeInterval(3),
				updatedAt: base.addingTimeInterval(4)
			)
		)
		try store.context.save()
		let loader = SwiftDataRegisterLoader(
			container: store.container,
			searchTextBackfillBatchSize: 2
		)

		let result = try await loader.summaries(
			onRegisterBin: historyID,
			matching: "preserved file"
		)
		#expect(result.visible.map(\.id) == [id])

		let persisted = try #require(try store.fetchRegister(id: id))
		let persistedSnapshot = RegisterSnapshot(model: persisted)
		#expect(persistedSnapshot.kind == .files)
		#expect(persistedSnapshot.text == "Preserved Body")
		#expect(persistedSnapshot.sourceAppBundleID == "com.example.App")
		#expect(persistedSnapshot.sourceAppName == "Preserved App")
		#expect(persistedSnapshot.snapshotPayload == snapshotData)
		#expect(persistedSnapshot.localPayload == localPayload)
		#expect(persistedSnapshot.localMetadataPayload == metadataData)
		#expect(persistedSnapshot.isSyncEligible == false)
		#expect(persistedSnapshot.captureTime == base.addingTimeInterval(2))
		#expect(persistedSnapshot.entryTime == base.addingTimeInterval(3))
		#expect(persistedSnapshot.updatedAt == base.addingTimeInterval(4))
		#expect(
			try #require(persisted.searchableText).contains(
				"Preserved File.txt"
			)
		)
	}
}
