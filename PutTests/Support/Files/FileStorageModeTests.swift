import Foundation
import Testing

@testable import Put

struct FileStorageModeTests {
	@Test func storageModePersistsDeviceLocallyAndAppliesOnlyToFutureCaptures()
		async throws
	{
		let root = try FileTestFixtures.makeTempDirectory()
		let firstFile = try FileTestFixtures.writeFile("first.txt", in: root)
		let secondFile = try FileTestFixtures.writeFile("second.txt", in: root)
		let harness = try FileCaptureHarness(readsStorageModeFromStore: true)
		#expect(try harness.store.fileStorageMode() == .reference)
		let beforeSetting = try harness.store.projectionSnapshot()

		let firstID = try #require(
			(await harness.copySnapshot(
				FileTestFixtures.snapshot(files: [firstFile])
			))?.registerID
		)
		#expect(
			try harness.store.register(id: firstID)?.localMetadata?.storageMode
				== .reference
		)

		try harness.store.setFileStorageMode(.storeCopies)
		#expect(try harness.store.fileStorageMode() == .storeCopies)
		#expect(try harness.store.projectionSnapshot() == beforeSetting)

		let secondID = try #require(
			(await harness.copySnapshot(
				FileTestFixtures.snapshot(files: [secondFile]),
				at: CaptureTestSupport.baseTime.addingTimeInterval(1)
			))?.registerID
		)
		let first = try #require(try harness.store.register(id: firstID))
		let second = try #require(try harness.store.register(id: secondID))
		#expect(first.localMetadata?.storageMode == .reference)
		#expect(second.localMetadata?.storageMode == .storeCopies)

		try FileManager.default.removeItem(at: firstFile)
		try FileManager.default.removeItem(at: secondFile)
		#expect(
			harness.fileReferences.missingReferences(for: first).map(
				\.displayName
			)
				== ["first.txt"]
		)
		#expect(harness.fileReferences.missingReferences(for: second).isEmpty)
		let plan = try #require(
			await CommitPlanner.plan(
				for: second,
				fileReferences: harness.fileReferences
			)
		)
		let restored = try #require(
			plan.pasteboardSnapshot.items.first?.firstFileURL
		)
		#expect(restored.path.hasPrefix(harness.managedStore.rootURL.path))
	}

	@Test func concealedFileSnapshotIsSkippedBeforeAnyBookmarkOrCopy()
		async throws
	{
		let root = try FileTestFixtures.makeTempDirectory()
		let file = try FileTestFixtures.writeFile("secret.txt", in: root)
		let item = PasteboardItemSnapshot(representations: [
			PasteboardRepresentationSnapshot(
				type: PasteboardTypeName.fileURL,
				data: Data(file.absoluteString.utf8)
			),
			PasteboardRepresentationSnapshot(
				type: PasteboardTypeName.concealedMarker,
				data: Data("1".utf8)
			),
		])
		let harness = try FileCaptureHarness(storageMode: .storeCopies)
		#expect(
			await harness.copySnapshot(PasteboardSnapshot(items: [item]))
				== .skipped(.concealed)
		)
		#expect(try harness.store.registers().isEmpty)
		#expect(harness.bookmarks.entries.isEmpty)
		#expect(harness.managedChildren.isEmpty)
	}
}
