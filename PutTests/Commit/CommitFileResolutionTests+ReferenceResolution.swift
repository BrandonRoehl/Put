import Foundation
import Testing

@testable import Put

extension CommitFileResolutionTests {
	@Test
	func
		referenceResolutionPreservesMixedSnapshotAndBalancesAccessOffMainActor()
		async throws
	{
		let root = try FileTestFixtures.makeTempDirectory()
		let fileA = try FileTestFixtures.writeFile(
			"a.txt",
			in: root,
			bytes: Data("A".utf8)
		)
		let fileB = try FileTestFixtures.writeFile("legacy-one.txt", in: root)
		let fileC = try FileTestFixtures.writeFile("legacy-two.txt", in: root)
		let opaque = Data([1, 2, 3])
		let snapshot = PasteboardSnapshot(items: [
			PasteboardItemSnapshot(representations: [
				PasteboardRepresentationSnapshot(
					type: PasteboardTypeName.fileURL,
					data: Data(fileA.absoluteString.utf8)
				),
				PasteboardRepresentationSnapshot(
					type: PasteboardTypeName.utf8PlainText,
					data: Data("a.txt".utf8)
				),
				PasteboardRepresentationSnapshot(
					type: "com.example.opaque",
					data: opaque
				),
			]),
			try FileTestFixtures.legacyFilenamesItem(paths: [
				fileB.path, fileC.path,
			]),
			PasteboardItemSnapshot(representations: [
				PasteboardRepresentationSnapshot(
					type: PasteboardTypeName.url,
					data: Data("https://example.com".utf8)
				),
				PasteboardRepresentationSnapshot(
					type: PasteboardTypeName.utf8PlainText,
					data: Data("note".utf8)
				),
				PasteboardRepresentationSnapshot(
					type: "com.example.payload",
					data: Data([4, 5, 6])
				),
			]),
		])
		let harness = try FileCaptureHarness(storageMode: .reference)
		let registerID = try #require(
			(await harness.copySnapshot(snapshot))?.registerID
		)
		let register = try #require(try harness.store.register(id: registerID))
		#expect(register.localMetadata?.storageMode == .reference)
		#expect(!register.isSyncEligible)
		#expect(!register.isProjectionEligible)
		#expect(try harness.store.projectionSnapshot().registers.isEmpty)

		let plan = try #require(
			await CommitPlanner.plan(
				for: register,
				fileReferences: harness.fileReferences
			)
		)
		#expect(plan.pasteboardSnapshot == snapshot)
		#expect(plan.pasteboardSnapshot.items.count == 3)
		#expect(
			plan.pasteboardSnapshot.items.map(\.representations.count) == [
				3, 1, 3,
			]
		)
		#expect(
			plan.pasteboardSnapshot.items[0].representations[2].data == opaque
		)
		#expect(plan.pasteboardSnapshot.items[2] == snapshot.items[2])

		#expect(harness.bookmarks.accessStarts == [fileA, fileB, fileC])
		#expect(harness.bookmarks.accessStops == [fileA, fileB, fileC])
		#expect(
			harness.bookmarks.accessStartOnMainThreads == [false, false, false]
		)
		#expect(
			harness.bookmarks.accessStopOnMainThreads == [false, false, false]
		)
	}

	@Test
	func
		deletedAndStaleReferenceBookmarksBlockOrResolveWithBalancedOffMainAccess()
		async throws
	{
		let root = try FileTestFixtures.makeTempDirectory()
		let file = try FileTestFixtures.writeFile("doc.txt", in: root)
		let snapshot = FileTestFixtures.snapshot(files: [file])
		let harness = try FileCaptureHarness(storageMode: .reference)
		let registerID = try #require(
			(await harness.copySnapshot(snapshot))?.registerID
		)
		let register = try #require(try harness.store.register(id: registerID))
		let bookmark = try #require(firstBookmark(in: register))

		try FileManager.default.removeItem(at: file)
		#expect(
			await CommitPlanner.plan(
				for: register,
				fileReferences: harness.fileReferences
			)
				== nil
		)
		#expect(harness.bookmarks.accessStarts.count == 1)
		#expect(harness.bookmarks.accessStops.count == 1)
		#expect(harness.bookmarks.accessStartOnMainThreads == [false])
		#expect(harness.bookmarks.accessStopOnMainThreads == [false])

		_ = try FileTestFixtures.writeFile("doc.txt", in: root)
		harness.bookmarks.entries[bookmark]?.isStale = true
		let plan = try #require(
			await CommitPlanner.plan(
				for: register,
				fileReferences: harness.fileReferences
			)
		)
		#expect(plan.pasteboardSnapshot == snapshot)
		#expect(harness.bookmarks.accessStarts.count == 2)
		#expect(harness.bookmarks.accessStops.count == 2)
		#expect(harness.bookmarks.accessStartOnMainThreads == [false, false])
		#expect(harness.bookmarks.accessStopOnMainThreads == [false, false])
	}
}
