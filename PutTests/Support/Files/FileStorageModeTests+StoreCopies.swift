import Foundation
import Testing

@testable import Put

extension FileStorageModeTests {
	@Test
	func storeCopiesCopiesFilesAndDirectoriesRecursivelyAndRestoresManagedURLs()
		async throws
	{
		let root = try FileTestFixtures.makeTempDirectory()
		let folder = root.appendingPathComponent("Folder", isDirectory: true)
		try FileManager.default.createDirectory(
			at: folder,
			withIntermediateDirectories: true
		)
		let nestedBytes = Data(repeating: 3, count: 800)
		try FileTestFixtures.writeFile(
			"deep/nested.bin",
			in: folder,
			bytes: nestedBytes
		)
		let fileBytes = Data(repeating: 7, count: 1_200)
		let file = try FileTestFixtures.writeFile(
			"doc.txt",
			in: root,
			bytes: fileBytes
		)
		let snapshot = FileTestFixtures.snapshot(files: [folder, file])

		let harness = try FileCaptureHarness(storageMode: .storeCopies)
		let registerID = try #require(
			(await harness.copySnapshot(snapshot))?.registerID
		)
		let register = try #require(try harness.store.register(id: registerID))
		#expect(register.kind == .files)
		#expect(!register.isSyncEligible)
		#expect(try harness.store.projectionSnapshot().registers.isEmpty)
		let metadata = try #require(register.localMetadata)
		#expect(metadata.storageMode == .storeCopies)
		#expect(metadata.files.map(\.displayName) == ["Folder", "doc.txt"])
		#expect(metadata.managedByteCount == 2_000)
		#expect(harness.managedChildren.count == 1)
		#expect(register.text == "\(folder.path)\n\(file.path)")

		let savedManagedURLs: [URL] = metadata.files.compactMap { entry in
			guard case .managedCopy(let relativePath) = entry.kind else {
				return nil
			}
			return harness.managedStore.url(forRelativePath: relativePath)
		}
		#expect(savedManagedURLs.count == 2)
		#expect(
			try Data(
				contentsOf: savedManagedURLs[0].appendingPathComponent(
					"deep/nested.bin"
				)
			) == nestedBytes
		)
		#expect(try Data(contentsOf: savedManagedURLs[1]) == fileBytes)
		#expect(register.searchableText.contains("doc.txt"))

		try FileManager.default.removeItem(at: folder)
		try FileManager.default.removeItem(at: file)
		let plan = try #require(
			await CommitPlanner.plan(
				for: register,
				fileReferences: harness.fileReferences
			)
		)
		let restoredURLs = plan.pasteboardSnapshot.items.compactMap(
			\.firstFileURL
		)
		#expect(restoredURLs.count == 2)
		#expect(
			restoredURLs[0].path.hasPrefix(harness.managedStore.rootURL.path)
		)
		#expect(restoredURLs[0].lastPathComponent == "Folder")
		#expect(restoredURLs[1].lastPathComponent == "doc.txt")
		#expect(
			try Data(
				contentsOf: restoredURLs[0].appendingPathComponent(
					"deep/nested.bin"
				)
			) == nestedBytes
		)
		#expect(try Data(contentsOf: restoredURLs[1]) == fileBytes)

		let plain = try #require(
			await CommitPlanner.plan(
				for: register,
				plainTextOnly: true,
				fileReferences: harness.fileReferences
			)
		)
		#expect(
			plain.pasteboardSnapshot
				== .plainText(restoredURLs.map(\.path).joined(separator: "\n"))
		)
	}
}
