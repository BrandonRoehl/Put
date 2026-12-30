import Foundation
import Testing

@testable import Put

private enum RelinkTestError: Error, Equatable {
    case failed
    case saveFailed
}

private nonisolated enum RelinkManagedOperation: Equatable, Sendable {
    case makeStaging
    case copy(source: URL, destination: URL)
    case byteCount(URL)
    case commit
    case delete(URL)
}

/// `@unchecked Sendable`: recorded operations and counters are lock-guarded;
/// failure switches are configured before the single awaited relink transaction.
private nonisolated final class RelinkRecordingManagedFileStore: ManagedFileStoring,
    @unchecked Sendable
{
    struct Observation: Equatable, Sendable {
        var operation: RelinkManagedOperation
        var isMainThread: Bool
    }

    private let base: ManagedFileStore
    private let lock = NSLock()
    private var observations: [Observation] = []
    private var copyAttempts = 0
    private var byteCountAttempts = 0

    var failMakeStaging = false
    var failCopyIndex: Int?
    var failByteCountIndex: Int?
    var failCommit = false

    init(rootURL: URL) {
        base = ManagedFileStore(rootURL: rootURL)
    }

    var rootURL: URL { base.rootURL }

    func groupURL(for groupID: UUID) -> URL {
        base.groupURL(for: groupID)
    }

    func url(forRelativePath relativePath: String) -> URL {
        base.url(forRelativePath: relativePath)
    }

    func stagingURL(for groupID: UUID) -> URL {
        base.stagingURL(for: groupID)
    }

    func exists(relativePath: String) -> Bool {
        base.exists(relativePath: relativePath)
    }

    func makeStagingDirectory(groupID: UUID) throws -> URL {
        record(.makeStaging)
        if failMakeStaging { throw RelinkTestError.failed }
        return try base.makeStagingDirectory(groupID: groupID)
    }

    func copyItem(at source: URL, to destination: URL) throws {
        let index = lock.withLock {
            let index = copyAttempts
            copyAttempts += 1
            return index
        }
        record(.copy(source: source, destination: destination))
        if failCopyIndex == index { throw RelinkTestError.failed }
        try base.copyItem(at: source, to: destination)
    }

    func byteCount(at url: URL) throws -> Int {
        let index = lock.withLock {
            let index = byteCountAttempts
            byteCountAttempts += 1
            return index
        }
        record(.byteCount(url))
        if failByteCountIndex == index { throw RelinkTestError.failed }
        return try base.byteCount(at: url)
    }

    func commit(staging: URL, groupID: UUID) throws {
        record(.commit)
        if failCommit { throw RelinkTestError.failed }
        try base.commit(staging: staging, groupID: groupID)
    }

    func delete(_ url: URL) {
        record(.delete(url))
        base.delete(url)
    }

    var recorded: [Observation] {
        lock.withLock { observations }
    }

    var operations: [RelinkManagedOperation] {
        recorded.map(\.operation)
    }

    private func record(_ operation: RelinkManagedOperation) {
        lock.withLock {
            observations.append(
                Observation(operation: operation, isMainThread: testIsMainThread())
            )
        }
    }
}

/// Executor and lifecycle witness around the nonisolated relink preparation seam.
///
/// `@unchecked Sendable`: events, inputs, gate continuations, and flags are guarded by `lock`.
/// The base service is installed once before any transaction and only read under the lock.
private nonisolated final class RelinkPreparationWitness: FileRelinkPreparing, @unchecked Sendable {
    enum Phase: String, Equatable, Sendable {
        case prepare
        case prepareRelink
        case finalize
        case discardStaged
        case discardFinalized
    }

    enum Boundary: String, Equatable, Sendable {
        case entry
        case exit
    }

    struct Event: Equatable, Sendable {
        var phase: Phase
        var boundary: Boundary
        var isMainActor: Bool
    }

    private let lock = NSLock()
    private var events: [Event] = []
    private var recordedInputs: [FileRelinkPreparationInput] = []
    private var baseStorage: (any FileRelinkPreparing)?
    private var gated = false
    private var requestCount = 0
    private var pending: [Int: CheckedContinuation<Void, Never>] = [:]
    private var waiters: [Int: [CheckedContinuation<Void, Never>]] = [:]
    private var released: Set<Int> = []
    private var cancelAfterPrepareFlag = false
    private var cancelAfterFinalizeFlag = false

    func install(_ base: any FileRelinkPreparing) {
        lock.withLock { baseStorage = base }
    }

    func setGate(_ enabled: Bool) {
        lock.withLock { gated = enabled }
    }

    func setCancelAfterPrepare(_ enabled: Bool) {
        lock.withLock { cancelAfterPrepareFlag = enabled }
    }

    func setCancelAfterFinalize(_ enabled: Bool) {
        lock.withLock { cancelAfterFinalizeFlag = enabled }
    }

    var recorded: [Event] {
        lock.withLock { events }
    }

    var inputs: [FileRelinkPreparationInput] {
        lock.withLock { recordedInputs }
    }

    func waitForRequest(_ index: Int = 0) async {
        await withCheckedContinuation { continuation in
            let isReady: Bool = lock.withLock {
                if pending[index] != nil || released.contains(index) { return true }
                waiters[index, default: []].append(continuation)
                return false
            }
            if isReady {
                continuation.resume()
            }
        }
    }

    func release(_ index: Int = 0) {
        let continuation: CheckedContinuation<Void, Never>? = lock.withLock {
            released.insert(index)
            return pending.removeValue(forKey: index)
        }
        continuation?.resume()
    }

    @concurrent
    func prepare(_ input: FileCapturePreparationInput) async throws -> StagedFileCapture {
        record(.prepare, .entry, isMainActor: #isolation is MainActor)
        do {
            let result = try await base().prepare(input)
            record(.prepare, .exit, isMainActor: #isolation is MainActor)
            return result
        } catch {
            record(.prepare, .exit, isMainActor: #isolation is MainActor)
            throw error
        }
    }

    @concurrent
    func prepareRelink(
        _ input: FileRelinkPreparationInput
    ) async throws -> StagedFileCapture {
        record(.prepareRelink, .entry, isMainActor: #isolation is MainActor)
        let index: Int = lock.withLock {
            let index = requestCount
            requestCount += 1
            recordedInputs.append(input)
            return index
        }
        let shouldGate: Bool = lock.withLock { gated && !released.contains(index) }
        if shouldGate {
            await withCheckedContinuation { continuation in
                let resumeImmediately: Bool = lock.withLock {
                    if released.contains(index) { return true }
                    pending[index] = continuation
                    let observers = waiters.removeValue(forKey: index) ?? []
                    observers.forEach { $0.resume() }
                    return false
                }
                if resumeImmediately {
                    continuation.resume()
                }
            }
        }
        do {
            let result = try await base().prepareRelink(input)
            if lock.withLock({ cancelAfterPrepareFlag }) {
                withUnsafeCurrentTask { $0?.cancel() }
            }
            record(.prepareRelink, .exit, isMainActor: #isolation is MainActor)
            return result
        } catch {
            record(.prepareRelink, .exit, isMainActor: #isolation is MainActor)
            throw error
        }
    }

    @concurrent
    func finalize(
        _ staged: StagedFileCapture
    ) async throws -> FinalizedFileCapture {
        record(.finalize, .entry, isMainActor: #isolation is MainActor)
        do {
            let result = try await base().finalize(staged)
            if lock.withLock({ cancelAfterFinalizeFlag }) {
                withUnsafeCurrentTask { $0?.cancel() }
            }
            record(.finalize, .exit, isMainActor: #isolation is MainActor)
            return result
        } catch {
            record(.finalize, .exit, isMainActor: #isolation is MainActor)
            throw error
        }
    }

    @concurrent
    func discardStaged(_ staged: StagedFileCapture) async {
        record(.discardStaged, .entry, isMainActor: #isolation is MainActor)
        await base().discardStaged(staged)
        record(.discardStaged, .exit, isMainActor: #isolation is MainActor)
    }

    @concurrent
    func discardFinalized(_ finalized: FinalizedFileCapture) async {
        record(.discardFinalized, .entry, isMainActor: #isolation is MainActor)
        await base().discardFinalized(finalized)
        record(.discardFinalized, .exit, isMainActor: #isolation is MainActor)
    }

    private func base() -> any FileRelinkPreparing {
        lock.withLock {
            guard let baseStorage else {
                fatalError("RelinkPreparationWitness base was not installed")
            }
            return baseStorage
        }
    }

    private func record(_ phase: Phase, _ boundary: Boundary, isMainActor: Bool) {
        lock.withLock {
            events.append(
                Event(phase: phase, boundary: boundary, isMainActor: isMainActor)
            )
        }
    }
}

/// `@unchecked Sendable` is unnecessary here but the store is MainActor-owned like the app store.
private final class RelinkPutStoreSpy: PutStore {
    let base: SwiftDataPutStore
    private(set) var savedRegisters: [RegisterSnapshot] = []
    private(set) var saveMainThreadFlags: [Bool] = []
    private(set) var registerReads: [UUID] = []
    private(set) var registerReadMainThreadFlags: [Bool] = []

    init(base: SwiftDataPutStore) {
        self.base = base
    }

    func saveRegister(_ register: RegisterSnapshot) throws {
        savedRegisters.append(register)
        saveMainThreadFlags.append(testIsMainThread())
        try base.saveRegister(register)
    }

    func register(id: UUID) throws -> RegisterSnapshot? {
        registerReads.append(id)
        registerReadMainThreadFlags.append(testIsMainThread())
        return try base.register(id: id)
    }

    func saveRegisterBin(_ board: RegisterBinSnapshot) throws { try base.saveRegisterBin(board) }
    func deleteRegisterBin(id: UUID) throws { try base.deleteRegisterBin(id: id) }
    func registerBin(id: UUID) throws -> RegisterBinSnapshot? { try base.registerBin(id: id) }
    func registerBins() throws -> [RegisterBinSnapshot] { try base.registerBins() }
    func createRegisterBin(
        name: String,
        color: RegisterBinPalette,
        at date: Date
    ) throws -> RegisterBinSnapshot {
        try base.createRegisterBin(name: name, color: color, at: date)
    }
    func renameRegisterBin(id: UUID, to name: String, at date: Date) throws -> RegisterBinSnapshot? {
        try base.renameRegisterBin(id: id, to: name, at: date)
    }
    func recolorRegisterBin(
        id: UUID,
        color: RegisterBinPalette,
        at date: Date
    ) throws -> RegisterBinSnapshot? {
        try base.recolorRegisterBin(id: id, color: color, at: date)
    }
    func reorderRegisterBins(_ orderedCustomIDs: [UUID], at date: Date) throws {
        try base.reorderRegisterBins(orderedCustomIDs, at: date)
    }
    func deleteCustomRegisterBin(id: UUID, at date: Date) throws {
        try base.deleteCustomRegisterBin(id: id, at: date)
    }
    func deleteRegister(id: UUID) throws { try base.deleteRegister(id: id) }
    @discardableResult
    func deleteRegisters(ids: [UUID], accessible: Set<UUID>) throws -> Set<UUID> {
        try base.deleteRegisters(ids: ids, accessible: accessible)
    }
    func registers() throws -> [RegisterSnapshot] { try base.registers() }
    func moveRegister(
        id: UUID,
        toRegisterBin destinationID: UUID,
        at date: Date
    ) throws -> RegisterSnapshot? {
        try base.moveRegister(id: id, toRegisterBin: destinationID, at: date)
    }
    func moveRegisters(
        ids: [UUID],
        toRegisterBin destinationID: UUID,
        at date: Date,
        accessible: Set<UUID>
    ) throws -> [UUID] {
        try base.moveRegisters(ids: ids, toRegisterBin: destinationID, at: date, accessible: accessible)
    }
    func refreshEntryTime(id: UUID, at date: Date) throws -> RegisterSnapshot? {
        try base.refreshEntryTime(id: id, at: date)
    }
    func setSetting(_ value: String, forKey key: String) throws {
        try base.setSetting(value, forKey: key)
    }
    func setting(forKey key: String) throws -> String? { try base.setting(forKey: key) }
    func setHistoryCapacity(_ count: Int) throws { try base.setHistoryCapacity(count) }
    func historyCapacity() throws -> Int { try base.historyCapacity() }
    func projectionSnapshot() throws -> ProjectionSnapshot { try base.projectionSnapshot() }
    func canonicalProjectionSource() throws -> CanonicalProjectionSource {
        try base.canonicalProjectionSource()
    }
    func applyRemoteRegisterBin(_ board: RegisterBinSnapshot) throws {
        try base.applyRemoteRegisterBin(board)
    }
    func applyRemoteRegister(_ register: ProjectedRegisterSnapshot) throws {
        try base.applyRemoteRegister(register)
    }
    func applyRemoteHistoryCapacity(_ count: Int, updatedAt: Date?) throws {
        try base.applyRemoteHistoryCapacity(count, updatedAt: updatedAt)
    }
    func applyRemote(_ snapshot: ProjectionSnapshot) throws { try base.applyRemote(snapshot) }
    func newestClipboardHistoryRegister() throws -> RegisterSnapshot? {
        try base.newestClipboardHistoryRegister()
    }
    func clipboardHistoryRegisters() throws -> [RegisterSnapshot] {
        try base.clipboardHistoryRegisters()
    }
    func trimClipboardHistory() throws { try base.trimClipboardHistory() }
    @discardableResult
    func trimClipboardHistory(at date: Date) throws -> [UUID] {
        try base.trimClipboardHistory(at: date)
    }
    @discardableResult
    func clearClipboardHistory() throws -> Int { try base.clearClipboardHistory() }
}

struct FileRelinkStagingTests {
    private let base = CaptureTestSupport.baseTime

    private func captureRegister(
        storageMode: FileStorageMode,
        files: [URL]
    ) async throws -> (harness: FileCaptureHarness, registerID: UUID, register: RegisterSnapshot) {
        let harness = try FileCaptureHarness(storageMode: storageMode)
        let registerID = try #require(
            (await harness.copySnapshot(FileTestFixtures.snapshot(files: files)))?.registerID
        )
        let register = try #require(try harness.store.register(id: registerID))
        return (harness, registerID, register)
    }

    private func makeRelinkService(
        harness: FileCaptureHarness,
        managed: (any ManagedFileStoring)? = nil,
        witness: RelinkPreparationWitness? = nil,
        byteCap: Int = RegisterByteAccounting.maxPersistedBytes
    ) -> LocalFileReferenceService {
        let service = LocalFileReferenceService(
            bookmarks: harness.bookmarks,
            managed: managed ?? harness.managedStore,
            byteCap: byteCap,
            fileRelinkPreparation: witness
        )
        witness?.install(service)
        return service
    }

    private func managedRelativePath(_ file: FileReferenceMetadata?) -> String? {
        guard case .managedCopy(let relativePath)? = file?.kind else { return nil }
        return relativePath
    }

    private func managedGroupName(_ relativePath: String) -> String {
        String(relativePath.split(separator: "/").first ?? "")
    }

    private func rootChildren(at root: URL) throws -> Set<String> {
        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: root.path) else { return [] }
        return Set(try fileManager.contentsOfDirectory(atPath: root.path))
    }

    @Test func referenceRelinkStagesBookmarkOffMainActorAndPreservesMetadata() async throws {
        let root = try FileTestFixtures.makeTempDirectory()
        let fileA = try FileTestFixtures.writeFile("a.txt", in: root, bytes: Data("A".utf8))
        let fileB = try FileTestFixtures.writeFile("b.txt", in: root, bytes: Data("BB".utf8))
        let (harness, registerID, original) = try await captureRegister(
            storageMode: .reference,
            files: [fileA, fileB]
        )
        let originalMetadata = try #require(original.localMetadata)
        let bookmarkCreationsAfterCapture = harness.bookmarks.creationMainThreadFlags.count
        try FileManager.default.removeItem(at: fileA)

        let replacement = try FileTestFixtures.writeFile(
            "replacement.txt",
            in: root,
            bytes: Data("replacement bytes".utf8)
        )
        let managed = RelinkRecordingManagedFileStore(
            rootURL: root.appendingPathComponent("relink-managed", isDirectory: true)
        )
        let witness = RelinkPreparationWitness()
        let service = makeRelinkService(harness: harness, managed: managed, witness: witness)
        let spy = RelinkPutStoreSpy(base: harness.store as! SwiftDataPutStore)

        let updated = try await service.relink(
            registerID: registerID,
            referenceIndex: 0,
            to: replacement,
            in: spy
        )
        let metadata = try #require(updated.localMetadata)
        #expect(metadata.storageMode == .reference)
        #expect(metadata.files.map(\.displayName) == ["replacement.txt", "b.txt"])
        #expect(metadata.files.map(\.originalPath) == [replacement.path, fileB.path])
        #expect(metadata.files[1] == originalMetadata.files[1])
        #expect(metadata.files[0].managedByteCount == 0)
        guard case .securityScopedBookmark(let bookmark) = metadata.files[0].kind else {
            Issue.record("Expected relinked bookmark reference")
            return
        }
        #expect(harness.bookmarks.url(forBookmark: bookmark) == replacement)

        #expect(harness.bookmarks.createdURLs.last == replacement)
        #expect(
            harness.bookmarks.creationMainThreadFlags.count
                == bookmarkCreationsAfterCapture + 1
        )
        #expect(harness.bookmarks.creationMainThreadFlags.suffix(1) == [false])
        #expect(managed.recorded.isEmpty)

        let events = witness.recorded
        #expect(events.contains { $0.phase == .prepareRelink && $0.boundary == .entry })
        #expect(events.contains { $0.phase == .prepareRelink && $0.boundary == .exit })
        #expect(events.contains { $0.phase == .finalize && $0.boundary == .entry })
        #expect(events.contains { $0.phase == .finalize && $0.boundary == .exit })
        #expect(!events.contains { $0.phase == .discardStaged })
        #expect(!events.contains { $0.phase == .discardFinalized })
        #expect(events.allSatisfy { !$0.isMainActor })
        #expect(witness.inputs.map(\.register) == [original])
        #expect(witness.inputs.map(\.referenceIndex) == [0])
        #expect(witness.inputs.map(\.replacementURL) == [replacement])

        let plan = try #require(
            await CommitPlanner.plan(for: updated, fileReferences: service)
        )
        #expect(
            plan.pasteboardSnapshot.items.compactMap(\.firstFileURL)
                == [replacement, fileB]
        )
        #expect(updated.text == "\(replacement.path)\n\(fileB.path)")
        #expect(updated.searchableText.contains("replacement.txt"))
        #expect(updated.searchableText.contains("b.txt"))
        #expect(updated.captureTime == original.captureTime)
        #expect(updated.entryTime == original.entryTime)
        #expect(updated.updatedAt != original.updatedAt)
        #expect(updated.persistedByteCount == RegisterByteAccounting.persistedBytes(for: updated))
        #expect(try spy.base.register(id: registerID) == updated)
        #expect(spy.savedRegisters == [updated])
        #expect(spy.saveMainThreadFlags == [true])
        #expect(!spy.registerReadMainThreadFlags.isEmpty)
        #expect(spy.registerReadMainThreadFlags.allSatisfy { $0 })
    }

    @Test func managedRelinkStagesCopiesCountsAndPreservesSiblingMetadata() async throws {
        let root = try FileTestFixtures.makeTempDirectory()
        let fileA = try FileTestFixtures.writeFile("a.txt", in: root, bytes: Data("A".utf8))
        let fileB = try FileTestFixtures.writeFile("b.txt", in: root, bytes: Data("BB".utf8))
        let (harness, registerID, original) = try await captureRegister(
            storageMode: .storeCopies,
            files: [fileA, fileB]
        )
        let originalMetadata = try #require(original.localMetadata)
        let originalARelative = try #require(managedRelativePath(originalMetadata.files[0]))
        let originalBRelative = try #require(managedRelativePath(originalMetadata.files[1]))
        let originalBURL = harness.managedStore.url(forRelativePath: originalBRelative)
        let originalBData = try Data(contentsOf: originalBURL)
        let originalGroupName = managedGroupName(originalARelative)
        #expect(managedGroupName(originalBRelative) == originalGroupName)
        try FileManager.default.removeItem(
            at: harness.managedStore.url(forRelativePath: originalARelative)
        )

        let replacementData = Data("replacement bytes!".utf8)
        let replacement = try FileTestFixtures.writeFile(
            "new-a.txt",
            in: root,
            bytes: replacementData
        )
        let managed = RelinkRecordingManagedFileStore(rootURL: harness.managedStore.rootURL)
        let witness = RelinkPreparationWitness()
        let service = makeRelinkService(harness: harness, managed: managed, witness: witness)
        let spy = RelinkPutStoreSpy(base: harness.store as! SwiftDataPutStore)

        let updated = try await service.relink(
            registerID: registerID,
            referenceIndex: 0,
            to: replacement,
            in: spy
        )
        let metadata = try #require(updated.localMetadata)
        #expect(metadata.storageMode == .storeCopies)
        #expect(metadata.files.map(\.displayName) == ["new-a.txt", "b.txt"])
        #expect(metadata.files.map(\.originalPath) == [replacement.path, fileB.path])
        #expect(metadata.files[1] == originalMetadata.files[1])
        #expect(metadata.files[0].managedByteCount == replacementData.count)
        #expect(metadata.files[1].managedByteCount == originalBData.count)
        #expect(metadata.managedByteCount == replacementData.count + originalBData.count)
        let newRelative = try #require(managedRelativePath(metadata.files[0]))
        let newGroupName = managedGroupName(newRelative)
        #expect(newGroupName != originalGroupName)
        let newManagedURL = harness.managedStore.url(forRelativePath: newRelative)
        #expect(try Data(contentsOf: newManagedURL) == replacementData)
        #expect(FileManager.default.fileExists(atPath: originalBURL.path))
        #expect(try Data(contentsOf: originalBURL) == originalBData)
        #expect(
            try rootChildren(at: harness.managedStore.rootURL)
                == [originalGroupName, newGroupName]
        )

        let operations = managed.operations
        #expect(operations.filter { $0 == .makeStaging }.count == 1)
        #expect(operations.filter { if case .copy = $0 { true } else { false } }.count == 1)
        #expect(operations.filter { if case .byteCount = $0 { true } else { false } }.count == 1)
        #expect(operations.filter { $0 == .commit }.count == 1)
        #expect(managed.recorded.allSatisfy { !$0.isMainThread })

        let events = witness.recorded
        #expect(events.contains { $0.phase == .prepareRelink })
        #expect(events.contains { $0.phase == .finalize })
        #expect(!events.contains { $0.phase == .discardStaged })
        #expect(!events.contains { $0.phase == .discardFinalized })
        #expect(events.allSatisfy { !$0.isMainActor })

        let plan = try #require(
            await CommitPlanner.plan(for: updated, fileReferences: service)
        )
        let restoredURLs = plan.pasteboardSnapshot.items.compactMap(\.firstFileURL)
        #expect(restoredURLs == [newManagedURL, originalBURL])
        #expect(updated.text == "\(replacement.path)\n\(fileB.path)")
        #expect(updated.searchableText.contains("new-a.txt"))
        #expect(updated.searchableText.contains("b.txt"))
        #expect(updated.captureTime == original.captureTime)
        #expect(updated.entryTime == original.entryTime)
        #expect(updated.updatedAt != original.updatedAt)
        #expect(updated.persistedByteCount == RegisterByteAccounting.persistedBytes(for: updated))
        #expect(try spy.base.register(id: registerID) == updated)
        #expect(spy.savedRegisters == [updated])
        #expect(spy.saveMainThreadFlags == [true])
    }

    @Test func managedRelinkCopyFailureCleansStagingAndPreservesOriginal() async throws {
        let root = try FileTestFixtures.makeTempDirectory()
        let originalFile = try FileTestFixtures.writeFile(
            "original.txt",
            in: root,
            bytes: Data("original".utf8)
        )
        let (harness, registerID, original) = try await captureRegister(
            storageMode: .storeCopies,
            files: [originalFile]
        )
        let originalRelative = try #require(
            managedRelativePath(original.localMetadata?.files[0])
        )
        let originalGroup = managedGroupName(originalRelative)
        let originalURL = harness.managedStore.url(forRelativePath: originalRelative)
        let replacement = try FileTestFixtures.writeFile(
            "replacement.txt",
            in: root,
            bytes: Data("replacement".utf8)
        )
        let managed = RelinkRecordingManagedFileStore(rootURL: harness.managedStore.rootURL)
        managed.failCopyIndex = 0
        let witness = RelinkPreparationWitness()
        let service = makeRelinkService(harness: harness, managed: managed, witness: witness)
        let spy = RelinkPutStoreSpy(base: harness.store as! SwiftDataPutStore)

        do {
            _ = try await service.relink(
                registerID: registerID,
                referenceIndex: 0,
                to: replacement,
                in: spy
            )
            Issue.record("Expected copy failure")
        } catch let error as FileReferenceError {
            #expect(error == .storageFailed)
        } catch {
            Issue.record("Unexpected error: \(error)")
        }

        let operations = managed.operations
        #expect(operations.contains(.makeStaging))
        #expect(operations.contains { if case .copy = $0 { true } else { false } })
        #expect(operations.contains { if case .delete = $0 { true } else { false } })
        #expect(!operations.contains(.commit))
        #expect(managed.recorded.allSatisfy { !$0.isMainThread })
        #expect(try rootChildren(at: harness.managedStore.rootURL) == [originalGroup])
        #expect(try Data(contentsOf: originalURL) == Data("original".utf8))
        #expect(try spy.base.register(id: registerID) == original)
        #expect(spy.savedRegisters.isEmpty)
        #expect(witness.recorded.allSatisfy { !$0.isMainActor })
    }

    @Test func managedRelinkByteCountFailureCleansStagingAndPreservesOriginal() async throws {
        let root = try FileTestFixtures.makeTempDirectory()
        let originalFile = try FileTestFixtures.writeFile(
            "original.txt",
            in: root,
            bytes: Data("original".utf8)
        )
        let (harness, registerID, original) = try await captureRegister(
            storageMode: .storeCopies,
            files: [originalFile]
        )
        let originalRelative = try #require(
            managedRelativePath(original.localMetadata?.files[0])
        )
        let originalGroup = managedGroupName(originalRelative)
        let originalURL = harness.managedStore.url(forRelativePath: originalRelative)
        let replacement = try FileTestFixtures.writeFile(
            "replacement.txt",
            in: root,
            bytes: Data("replacement".utf8)
        )
        let managed = RelinkRecordingManagedFileStore(rootURL: harness.managedStore.rootURL)
        managed.failByteCountIndex = 0
        let witness = RelinkPreparationWitness()
        let service = makeRelinkService(harness: harness, managed: managed, witness: witness)
        let spy = RelinkPutStoreSpy(base: harness.store as! SwiftDataPutStore)

        do {
            _ = try await service.relink(
                registerID: registerID,
                referenceIndex: 0,
                to: replacement,
                in: spy
            )
            Issue.record("Expected byte-count failure")
        } catch let error as FileReferenceError {
            #expect(error == .storageFailed)
        } catch {
            Issue.record("Unexpected error: \(error)")
        }

        let operations = managed.operations
        #expect(operations.contains(.makeStaging))
        #expect(operations.contains { if case .copy = $0 { true } else { false } })
        #expect(operations.contains { if case .byteCount = $0 { true } else { false } })
        #expect(operations.contains { if case .delete = $0 { true } else { false } })
        #expect(!operations.contains(.commit))
        #expect(managed.recorded.allSatisfy { !$0.isMainThread })
        #expect(try rootChildren(at: harness.managedStore.rootURL) == [originalGroup])
        #expect(try Data(contentsOf: originalURL) == Data("original".utf8))
        #expect(try spy.base.register(id: registerID) == original)
        #expect(spy.savedRegisters.isEmpty)
        #expect(witness.recorded.allSatisfy { !$0.isMainActor })
    }

    @Test func managedRelinkFinalizeFailureCleansStagingAndPreservesOriginal() async throws {
        let root = try FileTestFixtures.makeTempDirectory()
        let originalFile = try FileTestFixtures.writeFile("original.txt", in: root)
        let (harness, registerID, original) = try await captureRegister(
            storageMode: .storeCopies,
            files: [originalFile]
        )
        let originalRelative = try #require(
            managedRelativePath(original.localMetadata?.files[0])
        )
        let originalGroup = managedGroupName(originalRelative)
        let originalURL = harness.managedStore.url(forRelativePath: originalRelative)
        let originalData = try Data(contentsOf: originalURL)
        let replacement = try FileTestFixtures.writeFile("replacement.txt", in: root)
        let managed = RelinkRecordingManagedFileStore(rootURL: harness.managedStore.rootURL)
        managed.failCommit = true
        let witness = RelinkPreparationWitness()
        let service = makeRelinkService(harness: harness, managed: managed, witness: witness)
        let spy = RelinkPutStoreSpy(base: harness.store as! SwiftDataPutStore)

        do {
            _ = try await service.relink(
                registerID: registerID,
                referenceIndex: 0,
                to: replacement,
                in: spy
            )
            Issue.record("Expected finalize failure")
        } catch let error as FileReferenceError {
            #expect(error == .storageFailed)
        } catch {
            Issue.record("Unexpected error: \(error)")
        }

        let operations = managed.operations
        #expect(operations.contains(.commit))
        #expect(operations.contains { if case .delete = $0 { true } else { false } })
        #expect(managed.recorded.allSatisfy { !$0.isMainThread })
        #expect(try rootChildren(at: harness.managedStore.rootURL) == [originalGroup])
        #expect(try Data(contentsOf: originalURL) == originalData)
        #expect(try spy.base.register(id: registerID) == original)
        #expect(spy.savedRegisters.isEmpty)
        let events = witness.recorded
        #expect(events.contains { $0.phase == .discardStaged })
        #expect(!events.contains { $0.phase == .discardFinalized })
        #expect(events.allSatisfy { !$0.isMainActor })
    }

    @Test func referenceRelinkBookmarkFailurePreservesOriginal() async throws {
        let root = try FileTestFixtures.makeTempDirectory()
        let originalFile = try FileTestFixtures.writeFile("original.txt", in: root)
        let (harness, registerID, original) = try await captureRegister(
            storageMode: .reference,
            files: [originalFile]
        )
        let replacement = try FileTestFixtures.writeFile("replacement.txt", in: root)
        harness.bookmarks.failCreation = true
        let witness = RelinkPreparationWitness()
        let service = makeRelinkService(harness: harness, witness: witness)
        let spy = RelinkPutStoreSpy(base: harness.store as! SwiftDataPutStore)

        do {
            _ = try await service.relink(
                registerID: registerID,
                referenceIndex: 0,
                to: replacement,
                in: spy
            )
            Issue.record("Expected bookmark failure")
        } catch let error as FileReferenceError {
            #expect(error == .storageFailed)
        } catch {
            Issue.record("Unexpected error: \(error)")
        }

        #expect(harness.bookmarks.creationMainThreadFlags.last == false)
        #expect(try spy.base.register(id: registerID) == original)
        #expect(spy.savedRegisters.isEmpty)
        #expect(witness.recorded.allSatisfy { !$0.isMainActor })
    }

    @Test func relinkMissingSourceFailsWithoutArtifactsOrSave() async throws {
        let root = try FileTestFixtures.makeTempDirectory()
        let originalFile = try FileTestFixtures.writeFile("original.txt", in: root)
        let missing = root.appendingPathComponent("missing.txt")

        let (referenceHarness, referenceID, referenceOriginal) = try await captureRegister(
            storageMode: .reference,
            files: [originalFile]
        )
        let referenceBookmarkCount = referenceHarness.bookmarks.creationMainThreadFlags.count
        let referenceWitness = RelinkPreparationWitness()
        let referenceService = makeRelinkService(
            harness: referenceHarness,
            witness: referenceWitness
        )
        do {
            _ = try await referenceService.relink(
                registerID: referenceID,
                referenceIndex: 0,
                to: missing,
                in: referenceHarness.store
            )
            Issue.record("Expected missing source failure")
        } catch let error as FileReferenceError {
            #expect(error == .missingSource)
        } catch {
            Issue.record("Unexpected error: \(error)")
        }
        #expect(
            referenceHarness.bookmarks.creationMainThreadFlags.count
                == referenceBookmarkCount
        )
        #expect(try referenceHarness.store.register(id: referenceID) == referenceOriginal)
        #expect(referenceWitness.recorded.allSatisfy { !$0.isMainActor })

        let (managedHarness, managedID, managedOriginal) = try await captureRegister(
            storageMode: .storeCopies,
            files: [originalFile]
        )
        let originalRelative = try #require(
            managedRelativePath(managedOriginal.localMetadata?.files[0])
        )
        let originalGroup = managedGroupName(originalRelative)
        let managed = RelinkRecordingManagedFileStore(
            rootURL: managedHarness.managedStore.rootURL
        )
        let managedWitness = RelinkPreparationWitness()
        let managedService = makeRelinkService(
            harness: managedHarness,
            managed: managed,
            witness: managedWitness
        )
        do {
            _ = try await managedService.relink(
                registerID: managedID,
                referenceIndex: 0,
                to: missing,
                in: managedHarness.store
            )
            Issue.record("Expected missing source failure")
        } catch let error as FileReferenceError {
            #expect(error == .missingSource)
        } catch {
            Issue.record("Unexpected error: \(error)")
        }
        #expect(managed.recorded.isEmpty)
        #expect(
            try rootChildren(at: managedHarness.managedStore.rootURL) == [originalGroup]
        )
        #expect(
            try managedHarness.store.register(id: managedID) == managedOriginal
        )
        #expect(managedWitness.recorded.allSatisfy { !$0.isMainActor })
    }

    @Test func overCapRelinkDiscardsStagedCopyAndPreservesOriginal() async throws {
        let root = try FileTestFixtures.makeTempDirectory()
        let originalFile = try FileTestFixtures.writeFile(
            "original.txt",
            in: root,
            bytes: Data("original".utf8)
        )
        let (harness, registerID, original) = try await captureRegister(
            storageMode: .storeCopies,
            files: [originalFile]
        )
        let originalRelative = try #require(
            managedRelativePath(original.localMetadata?.files[0])
        )
        let originalGroup = managedGroupName(originalRelative)
        let originalURL = harness.managedStore.url(forRelativePath: originalRelative)
        let originalData = try Data(contentsOf: originalURL)
        let replacement = try FileTestFixtures.writeFile(
            "large-replacement.bin",
            in: root,
            bytes: Data(repeating: 7, count: 1_000)
        )
        let managed = RelinkRecordingManagedFileStore(rootURL: harness.managedStore.rootURL)
        let witness = RelinkPreparationWitness()
        let service = makeRelinkService(
            harness: harness,
            managed: managed,
            witness: witness,
            byteCap: original.persistedByteCount + 10
        )
        let spy = RelinkPutStoreSpy(base: harness.store as! SwiftDataPutStore)

        do {
            _ = try await service.relink(
                registerID: registerID,
                referenceIndex: 0,
                to: replacement,
                in: spy
            )
            Issue.record("Expected too-large failure")
        } catch let error as FileReferenceError {
            #expect(error == .tooLarge)
        } catch {
            Issue.record("Unexpected error: \(error)")
        }

        let operations = managed.operations
        #expect(operations.contains(.makeStaging))
        #expect(operations.contains { if case .copy = $0 { true } else { false } })
        #expect(operations.contains { if case .byteCount = $0 { true } else { false } })
        #expect(operations.contains { if case .delete = $0 { true } else { false } })
        #expect(!operations.contains(.commit))
        #expect(managed.recorded.allSatisfy { !$0.isMainThread })
        #expect(try rootChildren(at: harness.managedStore.rootURL) == [originalGroup])
        #expect(try Data(contentsOf: originalURL) == originalData)
        #expect(try spy.base.register(id: registerID) == original)
        #expect(spy.savedRegisters.isEmpty)
        let events = witness.recorded
        #expect(!events.contains { $0.phase == .finalize })
        #expect(events.contains { $0.phase == .discardStaged })
        #expect(!events.contains { $0.phase == .discardFinalized })
        #expect(events.allSatisfy { !$0.isMainActor })
    }

    @Test func preCancelledRelinkHasNoSideEffects() async throws {
        let root = try FileTestFixtures.makeTempDirectory()
        let originalFile = try FileTestFixtures.writeFile("original.txt", in: root)
        let (harness, registerID, original) = try await captureRegister(
            storageMode: .storeCopies,
            files: [originalFile]
        )
        let originalRelative = try #require(
            managedRelativePath(original.localMetadata?.files[0])
        )
        let originalGroup = managedGroupName(originalRelative)
        let replacement = try FileTestFixtures.writeFile("replacement.txt", in: root)
        let managed = RelinkRecordingManagedFileStore(rootURL: harness.managedStore.rootURL)
        let witness = RelinkPreparationWitness()
        let service = makeRelinkService(harness: harness, managed: managed, witness: witness)
        let spy = RelinkPutStoreSpy(base: harness.store as! SwiftDataPutStore)

        let task = Task { @MainActor in
            withUnsafeCurrentTask { $0?.cancel() }
            return try await service.relink(
                registerID: registerID,
                referenceIndex: 0,
                to: replacement,
                in: spy
            )
        }
        do {
            _ = try await task.value
            Issue.record("Expected cancellation")
        } catch is CancellationError {
        } catch {
            Issue.record("Unexpected error: \(error)")
        }

        #expect(managed.recorded.isEmpty)
        #expect(witness.recorded.isEmpty)
        #expect(try rootChildren(at: harness.managedStore.rootURL) == [originalGroup])
        #expect(try spy.base.register(id: registerID) == original)
        #expect(spy.savedRegisters.isEmpty)
    }

    @Test func cancellationAfterPrepareAndAfterFinalizeCleanNewArtifacts() async throws {
        let root = try FileTestFixtures.makeTempDirectory()
        let originalFile = try FileTestFixtures.writeFile("original.txt", in: root)
        let replacement = try FileTestFixtures.writeFile(
            "replacement.txt",
            in: root,
            bytes: Data("replacement".utf8)
        )

        let (afterPrepareHarness, afterPrepareID, afterPrepareOriginal) =
            try await captureRegister(storageMode: .storeCopies, files: [originalFile])
        let afterPrepareRelative = try #require(
            managedRelativePath(afterPrepareOriginal.localMetadata?.files[0])
        )
        let afterPrepareGroup = managedGroupName(afterPrepareRelative)
        let afterPrepareManaged = RelinkRecordingManagedFileStore(
            rootURL: afterPrepareHarness.managedStore.rootURL
        )
        let afterPrepareWitness = RelinkPreparationWitness()
        afterPrepareWitness.setCancelAfterPrepare(true)
        let afterPrepareService = makeRelinkService(
            harness: afterPrepareHarness,
            managed: afterPrepareManaged,
            witness: afterPrepareWitness
        )
        let afterPrepareSpy = RelinkPutStoreSpy(
            base: afterPrepareHarness.store as! SwiftDataPutStore)
        let afterPrepareTask = Task { @MainActor in
            try await afterPrepareService.relink(
                registerID: afterPrepareID,
                referenceIndex: 0,
                to: replacement,
                in: afterPrepareSpy
            )
        }
        do {
            _ = try await afterPrepareTask.value
            Issue.record("Expected cancellation after prepare")
        } catch is CancellationError {
        } catch {
            Issue.record("Unexpected error: \(error)")
        }
        let afterPrepareOperations = afterPrepareManaged.operations
        #expect(afterPrepareOperations.contains { if case .byteCount = $0 { true } else { false } })
        #expect(!afterPrepareOperations.contains(.commit))
        #expect(afterPrepareOperations.contains { if case .delete = $0 { true } else { false } })
        #expect(afterPrepareManaged.recorded.allSatisfy { !$0.isMainThread })
        #expect(
            try rootChildren(at: afterPrepareHarness.managedStore.rootURL)
                == [afterPrepareGroup]
        )
        #expect(try afterPrepareSpy.base.register(id: afterPrepareID) == afterPrepareOriginal)
        #expect(afterPrepareSpy.savedRegisters.isEmpty)
        let afterPrepareEvents = afterPrepareWitness.recorded
        #expect(afterPrepareEvents.contains { $0.phase == .discardStaged })
        #expect(!afterPrepareEvents.contains { $0.phase == .discardFinalized })
        #expect(afterPrepareEvents.allSatisfy { !$0.isMainActor })

        let (afterFinalizeHarness, afterFinalizeID, afterFinalizeOriginal) =
            try await captureRegister(storageMode: .storeCopies, files: [originalFile])
        let afterFinalizeRelative = try #require(
            managedRelativePath(afterFinalizeOriginal.localMetadata?.files[0])
        )
        let afterFinalizeGroup = managedGroupName(afterFinalizeRelative)
        let afterFinalizeManaged = RelinkRecordingManagedFileStore(
            rootURL: afterFinalizeHarness.managedStore.rootURL
        )
        let afterFinalizeWitness = RelinkPreparationWitness()
        afterFinalizeWitness.setCancelAfterFinalize(true)
        let afterFinalizeService = makeRelinkService(
            harness: afterFinalizeHarness,
            managed: afterFinalizeManaged,
            witness: afterFinalizeWitness
        )
        let afterFinalizeSpy = RelinkPutStoreSpy(
            base: afterFinalizeHarness.store as! SwiftDataPutStore)
        let afterFinalizeTask = Task { @MainActor in
            try await afterFinalizeService.relink(
                registerID: afterFinalizeID,
                referenceIndex: 0,
                to: replacement,
                in: afterFinalizeSpy
            )
        }
        do {
            _ = try await afterFinalizeTask.value
            Issue.record("Expected cancellation after finalize")
        } catch is CancellationError {
        } catch {
            Issue.record("Unexpected error: \(error)")
        }
        let afterFinalizeOperations = afterFinalizeManaged.operations
        #expect(afterFinalizeOperations.contains(.commit))
        #expect(afterFinalizeOperations.contains { if case .delete = $0 { true } else { false } })
        #expect(afterFinalizeManaged.recorded.allSatisfy { !$0.isMainThread })
        #expect(
            try rootChildren(at: afterFinalizeHarness.managedStore.rootURL)
                == [afterFinalizeGroup]
        )
        #expect(
            try afterFinalizeSpy.base.register(id: afterFinalizeID) == afterFinalizeOriginal
        )
        #expect(afterFinalizeSpy.savedRegisters.isEmpty)
        let afterFinalizeEvents = afterFinalizeWitness.recorded
        #expect(afterFinalizeEvents.contains { $0.phase == .discardFinalized })
        #expect(afterFinalizeEvents.allSatisfy { !$0.isMainActor })
    }

    @Test func managedRelinkSaveFailureRestoresPersistedStateAndDeletesNewCopy() async throws {
        let root = try FileTestFixtures.makeTempDirectory()
        let originalFile = try FileTestFixtures.writeFile(
            "original.txt",
            in: root,
            bytes: Data("original".utf8)
        )
        let (harness, registerID, original) = try await captureRegister(
            storageMode: .storeCopies,
            files: [originalFile]
        )
        let originalRelative = try #require(
            managedRelativePath(original.localMetadata?.files[0])
        )
        let originalGroup = managedGroupName(originalRelative)
        let originalURL = harness.managedStore.url(forRelativePath: originalRelative)
        let originalData = try Data(contentsOf: originalURL)
        let replacement = try FileTestFixtures.writeFile(
            "replacement.txt",
            in: root,
            bytes: Data("replacement".utf8)
        )
        let managed = RelinkRecordingManagedFileStore(rootURL: harness.managedStore.rootURL)
        let witness = RelinkPreparationWitness()
        let service = makeRelinkService(harness: harness, managed: managed, witness: witness)
        let spy = RelinkPutStoreSpy(base: harness.store as! SwiftDataPutStore)
        spy.base.injectedSaveFailure = RelinkTestError.saveFailed

        do {
            _ = try await service.relink(
                registerID: registerID,
                referenceIndex: 0,
                to: replacement,
                in: spy
            )
            Issue.record("Expected save failure")
        } catch let error as RelinkTestError {
            #expect(error == .saveFailed)
        } catch {
            Issue.record("Unexpected error: \(error)")
        }

        let operations = managed.operations
        #expect(operations.contains(.commit))
        #expect(operations.contains { if case .delete = $0 { true } else { false } })
        #expect(managed.recorded.allSatisfy { !$0.isMainThread })
        #expect(try rootChildren(at: harness.managedStore.rootURL) == [originalGroup])
        #expect(try Data(contentsOf: originalURL) == originalData)
        #expect(try spy.base.register(id: registerID) == original)
        #expect(try StorageFixtures.persistedRegisters(of: spy.base) == [original])
        #expect(spy.savedRegisters.count == 1)
        #expect(spy.saveMainThreadFlags == [true])
        let events = witness.recorded
        #expect(events.contains { $0.phase == .discardFinalized })
        #expect(events.allSatisfy { !$0.isMainActor })
    }

    @Test func referenceRelinkSaveFailureRestoresPersistedState() async throws {
        let root = try FileTestFixtures.makeTempDirectory()
        let originalFile = try FileTestFixtures.writeFile("original.txt", in: root)
        let (harness, registerID, original) = try await captureRegister(
            storageMode: .reference,
            files: [originalFile]
        )
        let replacement = try FileTestFixtures.writeFile("replacement.txt", in: root)
        let witness = RelinkPreparationWitness()
        let service = makeRelinkService(harness: harness, witness: witness)
        let spy = RelinkPutStoreSpy(base: harness.store as! SwiftDataPutStore)
        spy.base.injectedSaveFailure = RelinkTestError.saveFailed

        do {
            _ = try await service.relink(
                registerID: registerID,
                referenceIndex: 0,
                to: replacement,
                in: spy
            )
            Issue.record("Expected save failure")
        } catch let error as RelinkTestError {
            #expect(error == .saveFailed)
        } catch {
            Issue.record("Unexpected error: \(error)")
        }

        #expect(try spy.base.register(id: registerID) == original)
        #expect(try StorageFixtures.persistedRegisters(of: spy.base) == [original])
        #expect(spy.savedRegisters.count == 1)
        #expect(spy.saveMainThreadFlags == [true])
        let events = witness.recorded
        #expect(events.contains { $0.phase == .discardFinalized })
        #expect(events.allSatisfy { !$0.isMainActor })
    }

    @Test func overlappingRelinksCannotSaveStaleMetadataOverNewerRelink() async throws {
        let root = try FileTestFixtures.makeTempDirectory()
        let originalFile = try FileTestFixtures.writeFile(
            "original.txt",
            in: root,
            bytes: Data("original".utf8)
        )
        let (harness, registerID, original) = try await captureRegister(
            storageMode: .storeCopies,
            files: [originalFile]
        )
        let originalRelative = try #require(
            managedRelativePath(original.localMetadata?.files[0])
        )
        let originalGroup = managedGroupName(originalRelative)
        let replacementA = try FileTestFixtures.writeFile(
            "replacement-a.txt",
            in: root,
            bytes: Data("A".utf8)
        )
        let replacementBData = Data("BBBB".utf8)
        let replacementB = try FileTestFixtures.writeFile(
            "replacement-b.txt",
            in: root,
            bytes: replacementBData
        )
        let managed = RelinkRecordingManagedFileStore(rootURL: harness.managedStore.rootURL)
        let witness = RelinkPreparationWitness()
        witness.setGate(true)
        let service = makeRelinkService(harness: harness, managed: managed, witness: witness)
        let spy = RelinkPutStoreSpy(base: harness.store as! SwiftDataPutStore)

        let olderTask = Task { @MainActor in
            try await service.relink(
                registerID: registerID,
                referenceIndex: 0,
                to: replacementA,
                in: spy
            )
        }
        await witness.waitForRequest(0)
        let newerTask = Task { @MainActor in
            try await service.relink(
                registerID: registerID,
                referenceIndex: 0,
                to: replacementB,
                in: spy
            )
        }
        await witness.waitForRequest(1)

        witness.release(1)
        let newerUpdated = try await newerTask.value
        witness.release(0)
        do {
            _ = try await olderTask.value
            Issue.record("Expected older relink to be rejected as stale")
        } catch is CancellationError {
        } catch {
            Issue.record("Unexpected error: \(error)")
        }

        let metadata = try #require(newerUpdated.localMetadata)
        #expect(metadata.files[0].displayName == "replacement-b.txt")
        #expect(metadata.files[0].managedByteCount == replacementBData.count)
        let newerRelative = try #require(managedRelativePath(metadata.files[0]))
        let newerGroup = managedGroupName(newerRelative)
        #expect(newerGroup != originalGroup)
        let newerURL = harness.managedStore.url(forRelativePath: newerRelative)
        #expect(try Data(contentsOf: newerURL) == replacementBData)
        #expect(
            try rootChildren(at: harness.managedStore.rootURL)
                == [originalGroup, newerGroup]
        )
        #expect(try spy.base.register(id: registerID) == newerUpdated)
        #expect(try StorageFixtures.persistedRegisters(of: spy.base) == [newerUpdated])
        #expect(spy.savedRegisters == [newerUpdated])
        #expect(spy.saveMainThreadFlags == [true])
        #expect(witness.inputs.map(\.replacementURL) == [replacementA, replacementB])
        let events = witness.recorded
        #expect(events.contains { $0.phase == .discardFinalized })
        #expect(events.allSatisfy { !$0.isMainActor })
        #expect(managed.recorded.allSatisfy { !$0.isMainThread })
    }

    @Test func overlayRelinkStaysMainActorAndReloadsPersistedMetadata() async throws {
        let root = try FileTestFixtures.makeTempDirectory()
        let originalFile = try FileTestFixtures.writeFile("original.txt", in: root)
        let (harness, registerID, original) = try await captureRegister(
            storageMode: .reference,
            files: [originalFile]
        )
        try FileManager.default.removeItem(at: originalFile)
        let replacement = try FileTestFixtures.writeFile("replacement.txt", in: root)
        let witness = RelinkPreparationWitness()
        let service = makeRelinkService(harness: harness, witness: witness)
        let spy = RelinkPutStoreSpy(base: harness.store as! SwiftDataPutStore)
        let overlay = OverlayStore(
            store: spy,
            fileReferences: service,
            loader: SwiftDataRegisterLoader(
                container: (harness.store as! SwiftDataPutStore).container,
                fileReferences: service
            )
        )
        await overlay.presentForTesting()
        #expect(overlay.missingReferences(for: registerID).map(\.index) == [0])

        try await overlay.relinkMissingReference(
            registerID: registerID,
            referenceIndex: 0,
            to: replacement
        )
        await overlay.loadVisibleRegistersForTesting()

        #expect(overlay.missingReferences(for: registerID).isEmpty)
        #expect(spy.savedRegisters.count == 1)
        #expect(spy.saveMainThreadFlags == [true])
        #expect(spy.registerReadMainThreadFlags.allSatisfy { $0 })
        #expect(witness.recorded.allSatisfy { !$0.isMainActor })
        let persisted = try #require(try harness.store.register(id: registerID))
        #expect(persisted.localMetadata?.files[0].displayName == "replacement.txt")
        #expect(persisted.captureTime == original.captureTime)
    }
}
