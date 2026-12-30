import Foundation
import Testing

@testable import Put

struct FileRelinkTests {
    @Test func missingManagedCopyIsReportedAndRelinkedToNewManagedCopy() async throws {
        let root = try FileTestFixtures.makeTempDirectory()
        let file = try FileTestFixtures.writeFile("original.txt", in: root)
        let harness = try FileCaptureHarness(storageMode: .storeCopies)
        let registerID = try #require(
            (await harness.copySnapshot(
                FileTestFixtures.snapshot(files: [file])
            ))?.registerID
        )
        let register = try #require(try harness.store.register(id: registerID))
        let metadata = try #require(register.localMetadata)
        guard case .managedCopy(let relativePath)? = metadata.files.first?.kind else {
            Issue.record("Expected managed copy")
            return
        }
        let managedURL = harness.managedStore.url(forRelativePath: relativePath)
        try FileManager.default.removeItem(at: managedURL)

        let service = harness.fileReferences
        #expect(service.missingReferences(for: register).map(\.displayName) == ["original.txt"])
        #expect(await CommitPlanner.plan(for: register, fileReferences: service) == nil)

        let replacement = try FileTestFixtures.writeFile(
            "replacement.txt",
            in: root,
            bytes: Data("replacement bytes".utf8)
        )
        let updated = try await service.relink(
            registerID: registerID,
            referenceIndex: 0,
            to: replacement,
            in: harness.store
        )
        let updatedMetadata = try #require(updated.localMetadata)
        #expect(updatedMetadata.files[0].displayName == "replacement.txt")
        #expect(updatedMetadata.files[0].managedByteCount == 17)
        guard case .managedCopy(let newRelativePath) = updatedMetadata.files[0].kind else {
            Issue.record("Expected managed copy after relink")
            return
        }
        let newManagedURL = harness.managedStore.url(forRelativePath: newRelativePath)
        #expect(FileManager.default.fileExists(atPath: newManagedURL.path))
        #expect(try Data(contentsOf: newManagedURL) == Data("replacement bytes".utf8))
        #expect(service.missingReferences(for: updated).isEmpty)

        let plan = try #require(
            await CommitPlanner.plan(for: updated, fileReferences: service)
        )
        let restored = try #require(plan.pasteboardSnapshot.items.first?.firstFileURL)
        #expect(restored == newManagedURL)
        #expect(restored.path.hasPrefix(harness.managedStore.rootURL.path))
        #expect(restored != replacement)
    }

    @Test func legacyFilenamesRelinkOneElementAndPreserveOrder() async throws {
        let root = try FileTestFixtures.makeTempDirectory()
        let fileA = try FileTestFixtures.writeFile("a.txt", in: root)
        let fileB = try FileTestFixtures.writeFile("b.txt", in: root)
        let legacyItem = try FileTestFixtures.legacyFilenamesItem(
            paths: [fileA.path, fileB.path]
        )
        let snapshot = PasteboardSnapshot(items: [legacyItem])
        let harness = try FileCaptureHarness(storageMode: .reference)
        let registerID = try #require(
            (await harness.copySnapshot(snapshot))?.registerID
        )
        let register = try #require(try harness.store.register(id: registerID))
        try FileManager.default.removeItem(at: fileB)
        let service = harness.fileReferences
        #expect(service.missingReferences(for: register).map(\.index) == [1])

        let replacement = try FileTestFixtures.writeFile("new-b.txt", in: root)
        let updated = try await service.relink(
            registerID: registerID,
            referenceIndex: 1,
            to: replacement,
            in: harness.store
        )
        #expect(service.missingReferences(for: updated).isEmpty)
        let plan = try #require(
            await CommitPlanner.plan(for: updated, fileReferences: service)
        )
        let restoredRep = try #require(plan.pasteboardSnapshot.items.first?.representations.first)
        let restoredPaths = try #require(
            PasteboardItemSnapshot.parseFilenameList(restoredRep.data)
        )
        #expect(restoredPaths == [fileA.path, replacement.path])
    }
}
