import Foundation
import Testing

@testable import Put

struct FileCaptureTests {
    @Test func clipboardImagesCaptureLocallyAndRestoreDataInOrder() async throws {
        let png = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A])
        let tiff = Data([0x49, 0x49, 0x2A, 0x00])
        let snapshot = FileTestFixtures.imageSnapshot(types: [
            (PasteboardTypeName.png, png),
            (PasteboardTypeName.tiff, tiff),
        ])
        let harness = try FileCaptureHarness()
        let registerID = try #require(
            (await harness.copySnapshot(snapshot))?.registerID
        )
        let register = try #require(try harness.store.register(id: registerID))
        #expect(register.kind == .image)
        #expect(register.text == nil)
        #expect(register.localPayload == nil)
        #expect(!register.isSyncEligible)
        #expect(!register.isProjectionEligible)
        #expect(try harness.store.projectionSnapshot().registers.isEmpty)

        let plan = try #require(
            await CommitPlanner.plan(for: register, fileReferences: harness.fileReferences)
        )
        #expect(plan.pasteboardSnapshot == snapshot)
        #expect(plan.pasteboardSnapshot.items.count == 2)
        #expect(plan.pasteboardSnapshot.items[0].representations[0].data == png)
        #expect(plan.pasteboardSnapshot.items[1].representations[0].data == tiff)
        #expect(plan.pasteboardSnapshot.items[0].firstFileURL == nil)

        let pasteboard = FakePasteboard()
        let executor = CommitExecutor(
            pasteboard: pasteboard,
            toastPresenter: FakeToastPresenter(),
            recordOwnWrite: { _ in }
        )
        try executor.execute(plan)
        #expect(pasteboard.writtenSnapshots == [snapshot])
    }

    @Test func referenceModeCreatesBookmarksAndRestoresURLsInOriginalOrder() async throws {
        let directory = try FileTestFixtures.makeTempDirectory()
        let files = try (1...7).map {
            try FileTestFixtures.writeFile("file\($0).txt", in: directory)
        }
        let snapshot = FileTestFixtures.snapshot(files: files)
        let harness = try FileCaptureHarness()
        let registerID = try #require(
            (await harness.copySnapshot(snapshot))?.registerID
        )
        let register = try #require(try harness.store.register(id: registerID))
        #expect(register.kind == .files)
        #expect(register.text == files.map(\.path).joined(separator: "\n"))
        #expect(!register.isSyncEligible)
        #expect(try harness.store.projectionSnapshot().registers.isEmpty)
        #expect(register.searchableText.contains("file7.txt"))

        let metadata = try #require(register.localMetadata)
        #expect(metadata.storageMode == .reference)
        #expect(metadata.files.count == 7)
        #expect(metadata.files.map(\.displayName) == (1...7).map { "file\($0).txt" })
        for (index, file) in metadata.files.enumerated() {
            guard case .securityScopedBookmark(let bookmark) = file.kind else {
                Issue.record("Expected bookmark reference")
                continue
            }
            #expect(harness.bookmarks.url(forBookmark: bookmark) == files[index])
        }

        let plan = try #require(
            await CommitPlanner.plan(for: register, fileReferences: harness.fileReferences)
        )
        let restoredURLs = plan.pasteboardSnapshot.items.compactMap(\.firstFileURL)
        #expect(plan.pasteboardSnapshot == snapshot)
        #expect(restoredURLs == files)
        #expect(harness.bookmarks.accessStarts == harness.bookmarks.accessStops)
        #expect(harness.bookmarks.accessStarts.count == 7)

        let plain = try #require(
            await CommitPlanner.plan(
                for: register,
                plainTextOnly: true,
                fileReferences: harness.fileReferences
            )
        )
        #expect(plain.isPlainTextOnly)
        #expect(
            plain.pasteboardSnapshot
                == .plainText(files.map(\.path).joined(separator: "\n"))
        )
    }

    @Test func referenceModeSupportsDirectoriesPackagesZipsAndLegacyFilenames() async throws {
        let root = try FileTestFixtures.makeTempDirectory()
        let folder = root.appendingPathComponent("Folder", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try FileTestFixtures.writeFile("nested.txt", in: folder)
        let package = root.appendingPathComponent("Kit.app", isDirectory: true)
        try FileManager.default.createDirectory(at: package, withIntermediateDirectories: true)
        try FileTestFixtures.writeFile("Contents/info.txt", in: package)
        let zip = try FileTestFixtures.writeFile(
            "archive.zip",
            in: root,
            bytes: Data("PK\u{03}\u{04}".utf8)
        )
        let legacyPaths = [
            try FileTestFixtures.writeFile("legacy one.txt", in: root).path,
            try FileTestFixtures.writeFile("legacy two.txt", in: root).path,
        ]
        let legacyItem = try FileTestFixtures.legacyFilenamesItem(paths: legacyPaths)
        let snapshot = PasteboardSnapshot(items: [
            FileTestFixtures.fileItem(folder),
            FileTestFixtures.fileItem(package),
            FileTestFixtures.fileItem(zip),
            legacyItem,
        ])
        let harness = try FileCaptureHarness()
        let registerID = try #require(
            (await harness.copySnapshot(snapshot))?.registerID
        )
        let register = try #require(try harness.store.register(id: registerID))
        #expect(register.kind == .files)
        let metadata = try #require(register.localMetadata)
        #expect(metadata.files.count == 5)
        #expect(metadata.files[4].itemIndex == 3)
        #expect(metadata.files[4].elementIndex == 1)
        #expect(metadata.files[4].displayName == "legacy two.txt")
        #expect(register.searchableText.contains("legacy one.txt"))
        #expect(register.searchableText.contains("Kit.app"))

        let plan = try #require(
            await CommitPlanner.plan(for: register, fileReferences: harness.fileReferences)
        )
        #expect(plan.pasteboardSnapshot == snapshot)
        let legacyRep = plan.pasteboardSnapshot.items[3].representations[0]
        let restoredPaths = try #require(
            PasteboardItemSnapshot.parseFilenameList(legacyRep.data)
        )
        #expect(restoredPaths == legacyPaths)
    }
}
