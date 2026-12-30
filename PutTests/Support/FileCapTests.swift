import Foundation
import Testing

@testable import Put

private enum FailingSaveError: Error {
    case failed
}

struct FileCapTests {
    @Test func referenceModeCountsMetadataButNotTargetFileContents() async throws {
        let root = try FileTestFixtures.makeTempDirectory()
        let big = Data(repeating: 5, count: 100_000)
        let file = try FileTestFixtures.writeFile("large.bin", in: root, bytes: big)
        let harness = try FileCaptureHarness(byteCap: 4_096, storageMode: .reference)
        let outcome = await harness.copySnapshot(
            FileTestFixtures.snapshot(files: [file])
        )
        let registerID = try #require(outcome?.registerID)
        let register = try #require(try harness.store.register(id: registerID))
        #expect(register.localMetadata?.managedByteCount == 0)
        #expect(register.localMetadata?.storageMode == .reference)
        #expect(RegisterByteAccounting.persistedBytes(for: register) <= 4_096)
        #expect(RegisterByteAccounting.persistedBytes(for: register) < big.count)
        #expect(harness.managedChildren.isEmpty)
    }

    @Test func storeCopiesCountsDirectoryContentsAndRejectsOverCapWithCleanup()
        async throws
    {
        let root = try FileTestFixtures.makeTempDirectory()
        let folder = root.appendingPathComponent("BigFolder", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try FileTestFixtures.writeFile(
            "nested/payload.bin",
            in: folder,
            bytes: Data(repeating: 9, count: 5_000)
        )
        let harness = try FileCaptureHarness(byteCap: 2_048, storageMode: .storeCopies)
        let outcome = await harness.copySnapshot(
            FileTestFixtures.snapshot(files: [folder])
        )
        #expect(outcome == .skipped(.tooLarge))
        #expect(try harness.store.registers().isEmpty)
        #expect(harness.managedChildren.isEmpty)
        #expect(harness.notices.specs.map(\.message) == ["Register is too large to save"])
    }

    @Test func failedCopyCleansStagingAndPersistsNoPartialRegister() async throws {
        let root = try FileTestFixtures.makeTempDirectory()
        let existing = try FileTestFixtures.writeFile("present.txt", in: root)
        let missing = root.appendingPathComponent("missing.txt")
        let harness = try FileCaptureHarness(storageMode: .storeCopies)
        let outcome = await harness.copySnapshot(
            FileTestFixtures.snapshot(files: [existing, missing])
        )
        #expect(outcome == .skipped(.storageFailed))
        #expect(try harness.store.registers().isEmpty)
        #expect(harness.managedChildren.isEmpty)
        #expect(harness.notices.specs.isEmpty)
    }

    @Test func failedBookmarkCreationSkipsWithoutPartialRegister() async throws {
        let root = try FileTestFixtures.makeTempDirectory()
        let file = try FileTestFixtures.writeFile("doc.txt", in: root)
        let harness = try FileCaptureHarness(storageMode: .reference)
        harness.bookmarks.failCreation = true
        let outcome = await harness.copySnapshot(
            FileTestFixtures.snapshot(files: [file])
        )
        #expect(outcome == .skipped(.storageFailed))
        #expect(try harness.store.registers().isEmpty)
        #expect(harness.notices.specs.isEmpty)
    }

    @Test func failedSaveCleansUpCommittedManagedCopies() async throws {
        let root = try FileTestFixtures.makeTempDirectory()
        let file = try FileTestFixtures.writeFile("doc.txt", in: root)
        let store = try StorageFixtures.makeStore()
        try store.saveRegisterBin(.clipboardHistory(updatedAt: CaptureTestSupport.baseTime))
        let harness = try FileCaptureHarness(
            storageMode: .storeCopies,
            store: store
        )
        store.injectedSaveFailure = FailingSaveError.failed
        let outcome = await harness.copySnapshot(
            FileTestFixtures.snapshot(files: [file])
        )
        #expect(outcome == .skipped(.storageFailed))
        #expect(try store.registers().isEmpty)
        #expect(try StorageFixtures.persistedRegisters(of: store).isEmpty)
        #expect(harness.managedChildren.isEmpty)
    }

}
