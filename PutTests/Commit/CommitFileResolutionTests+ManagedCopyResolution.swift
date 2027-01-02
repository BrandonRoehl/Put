import Foundation
import Testing

@testable import Put

extension CommitFileResolutionTests {
	@Test
	func managedCopyResolutionPreservesMixedSnapshotAndLocalOnlyEligibility()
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
					data: Data([1, 2, 3])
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
		let harness = try FileCaptureHarness(storageMode: .storeCopies)
		let registerID = try #require(
			(await harness.copySnapshot(snapshot))?.registerID
		)
		let register = try #require(try harness.store.register(id: registerID))
		let metadata = try #require(register.localMetadata)
		#expect(metadata.storageMode == .storeCopies)
		#expect(metadata.files.count == 3)
		#expect(!register.isSyncEligible)
		#expect(!register.isProjectionEligible)
		#expect(try harness.store.projectionSnapshot().registers.isEmpty)

		try FileManager.default.removeItem(at: fileA)
		try FileManager.default.removeItem(at: fileB)
		try FileManager.default.removeItem(at: fileC)
		let plan = try #require(
			await CommitPlanner.plan(
				for: register,
				fileReferences: harness.fileReferences
			)
		)
		let resolved = plan.pasteboardSnapshot
		#expect(resolved.items.count == 3)
		#expect(resolved.items.map(\.representations.count) == [3, 1, 3])
		#expect(
			resolved.items[1].representations.first?.type
				== PasteboardTypeName.legacyFilenames
		)
		#expect(resolved.items[2] == snapshot.items[2])
		let resolvedA = try #require(resolved.items[0].firstFileURL)
		#expect(resolvedA.path.hasPrefix(harness.managedStore.rootURL.path))
		#expect(resolvedA.lastPathComponent == "a.txt")
		#expect(resolved.items[0].representations[1].data == Data("a.txt".utf8))
		#expect(resolved.items[0].representations[2].data == Data([1, 2, 3]))
		let legacyRep = resolved.items[1].representations[0]
		let legacyPaths = try #require(
			PasteboardItemSnapshot.parseFilenameList(legacyRep.data)
		)
		#expect(legacyPaths.count == 2)
		#expect(
			legacyPaths.allSatisfy {
				$0.hasPrefix(harness.managedStore.rootURL.path)
			}
		)
		#expect(
			legacyPaths.map { URL(fileURLWithPath: $0).lastPathComponent } == [
				"legacy-one.txt", "legacy-two.txt",
			]
		)
		#expect(FileManager.default.fileExists(atPath: resolvedA.path))
	}
}
