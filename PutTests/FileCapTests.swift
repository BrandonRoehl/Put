import Foundation
import Testing

@testable import Put

private enum FailingSaveError: Error {
    case failed
}

@MainActor
private final class FailingSaveStore: PutStore {
    let base: any PutStore

    init(base: any PutStore) {
        self.base = base
    }

    func savePutboard(_ board: PutboardSnapshot) throws { try base.savePutboard(board) }
    func deletePutboard(id: UUID) throws { try base.deletePutboard(id: id) }
    func putboard(id: UUID) throws -> PutboardSnapshot? { try base.putboard(id: id) }
    func putboards() throws -> [PutboardSnapshot] { try base.putboards() }
    func createPutboard(
        name: String,
        color: PutboardColor,
        at date: Date
    ) throws -> PutboardSnapshot {
        try base.createPutboard(name: name, color: color, at: date)
    }
    func renamePutboard(id: UUID, to name: String, at date: Date) throws -> PutboardSnapshot? {
        try base.renamePutboard(id: id, to: name, at: date)
    }
    func recolorPutboard(
        id: UUID,
        color: PutboardColor,
        at date: Date
    ) throws -> PutboardSnapshot? {
        try base.recolorPutboard(id: id, color: color, at: date)
    }
    func reorderPutboards(_ orderedCustomIDs: [UUID], at date: Date) throws {
        try base.reorderPutboards(orderedCustomIDs, at: date)
    }
    func deleteCustomPutboard(id: UUID, at date: Date) throws {
        try base.deleteCustomPutboard(id: id, at: date)
    }
    func saveRegister(_ register: RegisterSnapshot) throws { throw FailingSaveError.failed }
    func deleteRegister(id: UUID) throws { try base.deleteRegister(id: id) }
    func register(id: UUID) throws -> RegisterSnapshot? { try base.register(id: id) }
    func registers() throws -> [RegisterSnapshot] { try base.registers() }
    func moveRegister(
        id: UUID,
        toPutboard destinationID: UUID,
        at date: Date
    ) throws -> RegisterSnapshot? {
        try base.moveRegister(id: id, toPutboard: destinationID, at: date)
    }
    func moveRegisters(
        ids: [UUID],
        toPutboard destinationID: UUID,
        at date: Date
    ) throws -> [RegisterSnapshot] {
        try base.moveRegisters(ids: ids, toPutboard: destinationID, at: date)
    }
    func trimClipboardHistory() throws { try base.trimClipboardHistory() }
    func trimClipboardHistory(at date: Date) throws -> [UUID] {
        try base.trimClipboardHistory(at: date)
    }
    func setSetting(_ value: String, forKey key: String) throws {
        try base.setSetting(value, forKey: key)
    }
    func setting(forKey key: String) throws -> String? { try base.setting(forKey: key) }
    func setHistoryCapacity(_ count: Int) throws { try base.setHistoryCapacity(count) }
    func historyCapacity() throws -> Int { try base.historyCapacity() }
    func projectionSnapshot() throws -> ProjectionSnapshot { try base.projectionSnapshot() }
    func applyRemotePutboard(_ board: PutboardSnapshot) throws {
        try base.applyRemotePutboard(board)
    }
    func applyRemoteRegister(_ register: ProjectedRegisterSnapshot) throws {
        try base.applyRemoteRegister(register)
    }
    func applyRemoteHistoryCapacity(_ count: Int, updatedAt: Date?) throws {
        try base.applyRemoteHistoryCapacity(count, updatedAt: updatedAt)
    }
    func applyRemote(_ snapshot: ProjectionSnapshot) throws { try base.applyRemote(snapshot) }
}

@MainActor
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
        let base = try StorageFixtures.makeStore()
        try base.savePutboard(.clipboardHistory(updatedAt: CaptureTestSupport.baseTime))
        let harness = try FileCaptureHarness(
            storageMode: .storeCopies,
            store: FailingSaveStore(base: base)
        )
        let outcome = await harness.copySnapshot(
            FileTestFixtures.snapshot(files: [file])
        )
        #expect(outcome == .skipped(.storageFailed))
        #expect(try base.registers().isEmpty)
        #expect(harness.managedChildren.isEmpty)
    }

}
