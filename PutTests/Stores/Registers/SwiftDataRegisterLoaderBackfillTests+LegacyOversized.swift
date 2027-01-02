import Foundation
import SwiftData
import Testing

@testable import Put

extension SwiftDataRegisterLoaderBackfillTests {
	@Test
	func legacyOversizedRegisterBackfillsSearchTextWithoutTruncationOrDeletion()
		async throws
	{
		let store = try makeStore()
		let id = UUID()
		let body = String(repeating: "Legacy 😀", count: 500)
		let snapshot = PasteboardSnapshot.plainText(body)
		let snapshotPayload = try JSONEncoder().encode(snapshot)
		let localPayload = Data([1, 2, 3, 4])
		let metadata = LocalRegisterMetadata(
			storageMode: .storeCopies,
			files: [
				FileReferenceMetadata(
					itemIndex: 0,
					representationIndex: 0,
					elementIndex: 0,
					displayName: "Legacy 😀.bin",
					originalPath: "/tmp/Legacy 😀.bin",
					kind: .managedCopy(relativePath: "legacy/0/Legacy 😀.bin"),
					managedByteCount: 12
				)
			]
		)
		let metadataPayload = try JSONEncoder().encode(metadata)
		store.context.insert(
			Register(
				id: id,
				registerBinID: historyID,
				kindRawValue: RegisterKind.files.rawValue,
				text: body,
				sourceAppBundleID: "com.example.Legacy",
				sourceAppName: "Notes",
				snapshotPayload: snapshotPayload,
				localPayload: localPayload,
				localMetadataPayload: metadataPayload,
				searchableText: nil,
				isSyncEligible: false,
				captureTime: base.addingTimeInterval(2),
				entryTime: base.addingTimeInterval(3),
				updatedAt: base.addingTimeInterval(4)
			)
		)
		try store.context.save()
		let legacy = try #require(try store.register(id: id))
		#expect(RegisterByteAccounting.persistedBytes(for: legacy) > 512)

		let loader = SwiftDataRegisterLoader(
			container: store.container,
			searchTextBackfillBatchSize: 2
		)
		let result = try await loader.summaries(
			onRegisterBin: historyID,
			matching: "legacy"
		)
		#expect(result.visible.map(\.id) == [id])

		let expectedSearch = "\(body)\nLegacy 😀.bin\nNotes"
		let persisted = try #require(try store.fetchRegister(id: id))
		#expect(persisted.searchableText == expectedSearch)
		#expect(persisted.text == body)
		#expect(persisted.snapshotPayload == snapshotPayload)
		#expect(persisted.localPayload == localPayload)
		#expect(persisted.localMetadataPayload == metadataPayload)
		#expect(try store.registers().map(\.id) == [id])
	}
}
