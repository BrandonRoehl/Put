import Foundation
import Testing

@testable import Put

struct FileStorageModeTests {
    @Test func storeCopiesCopiesFilesAndDirectoriesRecursivelyAndRestoresManagedURLs()
        async throws
    {
        let root = try FileTestFixtures.makeTempDirectory()
        let folder = root.appendingPathComponent("Folder", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let nestedBytes = Data(repeating: 3, count: 800)
        try FileTestFixtures.writeFile("deep/nested.bin", in: folder, bytes: nestedBytes)
        let fileBytes = Data(repeating: 7, count: 1_200)
        let file = try FileTestFixtures.writeFile("doc.txt", in: root, bytes: fileBytes)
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
            guard case .managedCopy(let relativePath) = entry.kind else { return nil }
            return harness.managedStore.url(forRelativePath: relativePath)
        }
        #expect(savedManagedURLs.count == 2)
        #expect(
            try Data(
                contentsOf: savedManagedURLs[0].appendingPathComponent(
                    "deep/nested.bin"
                )) == nestedBytes)
        #expect(try Data(contentsOf: savedManagedURLs[1]) == fileBytes)
        #expect(register.searchableText.contains("doc.txt"))

        try FileManager.default.removeItem(at: folder)
        try FileManager.default.removeItem(at: file)
        let plan = try #require(
            await CommitPlanner.plan(for: register, fileReferences: harness.fileReferences)
        )
        let restoredURLs = plan.pasteboardSnapshot.items.compactMap(\.firstFileURL)
        #expect(restoredURLs.count == 2)
        #expect(restoredURLs[0].path.hasPrefix(harness.managedStore.rootURL.path))
        #expect(restoredURLs[0].lastPathComponent == "Folder")
        #expect(restoredURLs[1].lastPathComponent == "doc.txt")
        #expect(
            try Data(
                contentsOf: restoredURLs[0].appendingPathComponent(
                    "deep/nested.bin"
                )) == nestedBytes)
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

    @Test func storageModePersistsDeviceLocallyAndAppliesOnlyToFutureCaptures() async throws {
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
        #expect(try harness.store.register(id: firstID)?.localMetadata?.storageMode == .reference)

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
            harness.fileReferences.missingReferences(for: first).map(\.displayName)
                == ["first.txt"]
        )
        #expect(harness.fileReferences.missingReferences(for: second).isEmpty)
        let plan = try #require(
            await CommitPlanner.plan(for: second, fileReferences: harness.fileReferences)
        )
        let restored = try #require(plan.pasteboardSnapshot.items.first?.firstFileURL)
        #expect(restored.path.hasPrefix(harness.managedStore.rootURL.path))
    }

    @Test func fileSnapshotCoalescingUsesFullEqualityWithoutExtraCopies() async throws {
        let root = try FileTestFixtures.makeTempDirectory()
        let a = try FileTestFixtures.writeFile("a.txt", in: root)
        let b = try FileTestFixtures.writeFile("b.txt", in: root)
        let harness = try FileCaptureHarness(storageMode: .storeCopies)
        let snapshot = FileTestFixtures.snapshot(files: [a, b])

        let firstID = try #require(
            (await harness.copySnapshot(snapshot))?.registerID
        )
        #expect(harness.managedChildren.count == 1)
        let coalesced = await harness.copySnapshot(
            snapshot,
            at: CaptureTestSupport.baseTime.addingTimeInterval(10)
        )
        #expect(coalesced == .coalesced(firstID))
        #expect(try harness.store.registers().count == 1)
        #expect(harness.managedChildren.count == 1)

        let reordered = FileTestFixtures.snapshot(files: [b, a])
        let secondID = try #require(
            (await harness.copySnapshot(
                reordered,
                at: CaptureTestSupport.baseTime.addingTimeInterval(20)
            ))?.registerID
        )
        #expect(secondID != firstID)
        #expect(try harness.store.registers().count == 2)
        #expect(harness.managedChildren.count == 2)
    }

    @Test func concealedFileSnapshotIsSkippedBeforeAnyBookmarkOrCopy() async throws {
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
