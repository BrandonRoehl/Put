import Foundation
import Testing

@testable import Put

private enum FilePreparationInjectedError: Error {
    case failed
}

private nonisolated enum RecordedManagedOperation: Equatable, Sendable {
    case makeStaging
    case copy(source: URL, destination: URL)
    case byteCount(URL)
    case commit
    case delete(URL)
}

/// `@unchecked Sendable`: observations and counters are lock-guarded; failure switches are
/// configured before capture and only read by the single awaited capture transaction.
private nonisolated final class RecordingManagedFileStore: ManagedFileStoring, @unchecked Sendable {
    struct Observation: Equatable, Sendable {
        var operation: RecordedManagedOperation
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
        if failMakeStaging { throw FilePreparationInjectedError.failed }
        return try base.makeStagingDirectory(groupID: groupID)
    }

    func copyItem(at source: URL, to destination: URL) throws {
        let index = nextCopyAttempt()
        record(.copy(source: source, destination: destination))
        if failCopyIndex == index { throw FilePreparationInjectedError.failed }
        try base.copyItem(at: source, to: destination)
    }

    func byteCount(at url: URL) throws -> Int {
        let index = nextByteCountAttempt()
        record(.byteCount(url))
        if failByteCountIndex == index { throw FilePreparationInjectedError.failed }
        return try base.byteCount(at: url)
    }

    func commit(staging: URL, groupID: UUID) throws {
        record(.commit)
        if failCommit { throw FilePreparationInjectedError.failed }
        try base.commit(staging: staging, groupID: groupID)
    }

    func delete(_ url: URL) {
        record(.delete(url))
        base.delete(url)
    }

    var recorded: [Observation] {
        lock.lock()
        defer { lock.unlock() }
        return observations
    }

    private func record(_ operation: RecordedManagedOperation) {
        lock.lock()
        observations.append(
            Observation(operation: operation, isMainThread: Thread.isMainThread)
        )
        lock.unlock()
    }

    private func nextCopyAttempt() -> Int {
        lock.lock()
        defer { lock.unlock() }
        let index = copyAttempts
        copyAttempts += 1
        return index
    }

    private func nextByteCountAttempt() -> Int {
        lock.lock()
        defer { lock.unlock() }
        let index = byteCountAttempts
        byteCountAttempts += 1
        return index
    }
}

/// `@unchecked Sendable`: recorded executor events are lock-guarded for the witness wrapper.
private nonisolated final class FilePreparationExecutorWitness: @unchecked Sendable {
    enum Phase: String, Equatable, Sendable {
        case prepare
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
    private var preparationInputs: [FileCapturePreparationInput] = []

    func record(
        _ phase: Phase,
        _ boundary: Boundary,
        isMainActor: Bool,
        input: FileCapturePreparationInput? = nil
    ) {
        lock.lock()
        events.append(Event(phase: phase, boundary: boundary, isMainActor: isMainActor))
        if let input {
            preparationInputs.append(input)
        }
        lock.unlock()
    }

    var recorded: [Event] {
        lock.lock()
        defer { lock.unlock() }
        return events
    }

    var inputs: [FileCapturePreparationInput] {
        lock.lock()
        defer { lock.unlock() }
        return preparationInputs
    }
}

private nonisolated struct ExecutorWitnessFilePreparation: FileCapturePreparing {
    let base: any FileCapturePreparing
    let witness: FilePreparationExecutorWitness

    @concurrent
    func prepare(_ input: FileCapturePreparationInput) async throws -> StagedFileCapture {
        witness.record(.prepare, .entry, isMainActor: #isolation is MainActor, input: input)
        do {
            let result = try await base.prepare(input)
            witness.record(.prepare, .exit, isMainActor: #isolation is MainActor)
            return result
        } catch {
            witness.record(.prepare, .exit, isMainActor: #isolation is MainActor)
            throw error
        }
    }

    @concurrent
    func finalize(_ staged: StagedFileCapture) async throws -> FinalizedFileCapture {
        witness.record(.finalize, .entry, isMainActor: #isolation is MainActor)
        do {
            let result = try await base.finalize(staged)
            witness.record(.finalize, .exit, isMainActor: #isolation is MainActor)
            return result
        } catch {
            witness.record(.finalize, .exit, isMainActor: #isolation is MainActor)
            throw error
        }
    }

    @concurrent
    func discardStaged(_ staged: StagedFileCapture) async {
        witness.record(.discardStaged, .entry, isMainActor: #isolation is MainActor)
        await base.discardStaged(staged)
        witness.record(.discardStaged, .exit, isMainActor: #isolation is MainActor)
    }

    @concurrent
    func discardFinalized(_ finalized: FinalizedFileCapture) async {
        witness.record(.discardFinalized, .entry, isMainActor: #isolation is MainActor)
        await base.discardFinalized(finalized)
        witness.record(.discardFinalized, .exit, isMainActor: #isolation is MainActor)
    }
}

private nonisolated struct FailingFinalizeFilePreparation: FileCapturePreparing {
    let base: any FileCapturePreparing

    @concurrent
    func prepare(_ input: FileCapturePreparationInput) async throws -> StagedFileCapture {
        try await base.prepare(input)
    }

    @concurrent
    func finalize(_ staged: StagedFileCapture) async throws -> FinalizedFileCapture {
        throw FilePreparationInjectedError.failed
    }

    @concurrent
    func discardStaged(_ staged: StagedFileCapture) async {
        await base.discardStaged(staged)
    }

    @concurrent
    func discardFinalized(_ finalized: FinalizedFileCapture) async {
        await base.discardFinalized(finalized)
    }
}

private nonisolated struct CancellingAfterPrepareFilePreparation: FileCapturePreparing {
    let base: any FileCapturePreparing

    @concurrent
    func prepare(_ input: FileCapturePreparationInput) async throws -> StagedFileCapture {
        let staged = try await base.prepare(input)
        withUnsafeCurrentTask { $0?.cancel() }
        return staged
    }

    @concurrent
    func finalize(_ staged: StagedFileCapture) async throws -> FinalizedFileCapture {
        try await base.finalize(staged)
    }

    @concurrent
    func discardStaged(_ staged: StagedFileCapture) async {
        await base.discardStaged(staged)
    }

    @concurrent
    func discardFinalized(_ finalized: FinalizedFileCapture) async {
        await base.discardFinalized(finalized)
    }
}

private nonisolated struct PreCancelledFilePreparation: FileCapturePreparing {
    let base: any FileCapturePreparing

    @concurrent
    func prepare(_ input: FileCapturePreparationInput) async throws -> StagedFileCapture {
        withUnsafeCurrentTask { $0?.cancel() }
        return try await base.prepare(input)
    }

    @concurrent
    func finalize(_ staged: StagedFileCapture) async throws -> FinalizedFileCapture {
        try await base.finalize(staged)
    }

    @concurrent
    func discardStaged(_ staged: StagedFileCapture) async {
        await base.discardStaged(staged)
    }

    @concurrent
    func discardFinalized(_ finalized: FinalizedFileCapture) async {
        await base.discardFinalized(finalized)
    }
}

struct FileCapturePreparationTests {
    private let base = CaptureTestSupport.baseTime

    private func makeStore() throws -> SwiftDataPutStore {
        let store = try StorageFixtures.makeStore()
        try store.saveRegisterBin(.clipboardHistory(updatedAt: base))
        return store
    }

    private func makeProcessor(
        store: any PutStore,
        service: LocalFileReferenceService,
        mode: FileStorageMode,
        byteCap: Int = RegisterByteAccounting.maxPersistedBytes,
        filePreparation: (any FileCapturePreparing)? = nil
    ) -> RegisterCaptureProcessor {
        RegisterCaptureProcessor(
            store: store,
            rules: .standard,
            secureInput: FakeSecureInputProvider(),
            byteCap: byteCap,
            fileReferences: service,
            filePreparation: filePreparation,
            storageModeProvider: { mode }
        )
    }

    private func orderedSnapshot(in root: URL) throws -> (PasteboardSnapshot, [URL]) {
        let a = try FileTestFixtures.writeFile("a.txt", in: root, bytes: Data("a".utf8))
        let b = try FileTestFixtures.writeFile("b.txt", in: root, bytes: Data("bb".utf8))
        let c = try FileTestFixtures.writeFile("c.txt", in: root, bytes: Data("ccc".utf8))
        let d = try FileTestFixtures.writeFile("d.txt", in: root, bytes: Data("dddd".utf8))
        let e = try FileTestFixtures.writeFile("e.txt", in: root, bytes: Data("eeeee".utf8))
        let legacy = try FileTestFixtures.legacyFilenamesItem(paths: [b.path, c.path])
            .representations[0]
        let secondLegacy = try FileTestFixtures.legacyFilenamesItem(paths: [e.path])
            .representations[0]
        let snapshot = PasteboardSnapshot(items: [
            PasteboardItemSnapshot(representations: [
                PasteboardRepresentationSnapshot(
                    type: PasteboardTypeName.fileURL,
                    data: Data(a.absoluteString.utf8)
                ),
                PasteboardRepresentationSnapshot(
                    type: PasteboardTypeName.utf8PlainText,
                    data: Data("ignored text".utf8)
                ),
                legacy,
            ]),
            PasteboardItemSnapshot(representations: [
                PasteboardRepresentationSnapshot(
                    type: PasteboardTypeName.fileURL,
                    data: Data(d.absoluteString.utf8)
                ),
                secondLegacy,
            ]),
        ])
        return (snapshot, [a, b, c, d, e])
    }

    @Test func referenceModePreservesExactFileMetadataOrderOffMainActor() async throws {
        let root = try FileTestFixtures.makeTempDirectory()
        let (snapshot, urls) = try orderedSnapshot(in: root)
        let bookmarks = FakeBookmarkProvider()
        let managed = RecordingManagedFileStore(
            rootURL: root.appendingPathComponent("managed", isDirectory: true)
        )
        let service = LocalFileReferenceService(bookmarks: bookmarks, managed: managed)
        let witness = FilePreparationExecutorWitness()
        let store = try makeStore()
        let processor = makeProcessor(
            store: store,
            service: service,
            mode: .reference,
            filePreparation: ExecutorWitnessFilePreparation(base: service, witness: witness)
        )

        let outcome = try await processor.process(
            snapshot: snapshot,
            sourceApp: CaptureTestSupport.safari,
            at: base
        )
        let registerID = try #require(outcome.registerID)
        let register = try #require(try store.register(id: registerID))
        let metadata = try #require(register.localMetadata)
        #expect(metadata.storageMode == .reference)
        #expect(
            metadata.files.map { [$0.itemIndex, $0.representationIndex, $0.elementIndex] }
                == [
                    [0, 0, 0],
                    [0, 2, 0],
                    [0, 2, 1],
                    [1, 0, 0],
                    [1, 1, 0],
                ]
        )
        #expect(metadata.files.map(\.displayName) == urls.map(\.lastPathComponent))
        #expect(metadata.files.map(\.originalPath) == urls.map(\.path))
        #expect(metadata.files.allSatisfy { $0.managedByteCount == 0 })
        #expect(bookmarks.createdURLs == urls)
        #expect(bookmarks.creationMainThreadFlags == Array(repeating: false, count: 5))
        #expect(bookmarks.accessStarts.isEmpty)
        #expect(bookmarks.accessStops.isEmpty)
        #expect(!register.isSyncEligible)
        #expect(try store.projectionSnapshot().registers.isEmpty)
        #expect(managed.recorded.isEmpty)

        let events = witness.recorded
        #expect(events.contains { $0.phase == .prepare && $0.boundary == .entry })
        #expect(events.contains { $0.phase == .prepare && $0.boundary == .exit })
        #expect(events.contains { $0.phase == .finalize && $0.boundary == .entry })
        #expect(events.allSatisfy { !$0.isMainActor })
        #expect(witness.inputs.map(\.snapshot) == [snapshot])
        #expect(witness.inputs.map(\.mode) == [.reference])
    }

    @Test func storeCopiesStagesCopiesCountsBytesAndFinalizesOffMainActor() async throws {
        let root = try FileTestFixtures.makeTempDirectory()
        let folder = root.appendingPathComponent("Folder", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let nested = Data(repeating: 4, count: 300)
        try FileTestFixtures.writeFile("deep/nested.bin", in: folder, bytes: nested)
        let nestedTwo = Data(repeating: 2, count: 40)
        try FileTestFixtures.writeFile("other.bin", in: folder, bytes: nestedTwo)
        let fileBytes = Data(repeating: 7, count: 120)
        let file = try FileTestFixtures.writeFile("doc.txt", in: root, bytes: fileBytes)
        let snapshot = FileTestFixtures.snapshot(files: [folder, file])

        let bookmarks = FakeBookmarkProvider()
        let managed = RecordingManagedFileStore(
            rootURL: root.appendingPathComponent("managed", isDirectory: true)
        )
        let service = LocalFileReferenceService(bookmarks: bookmarks, managed: managed)
        let witness = FilePreparationExecutorWitness()
        let store = try makeStore()
        let processor = makeProcessor(
            store: store,
            service: service,
            mode: .storeCopies,
            filePreparation: ExecutorWitnessFilePreparation(base: service, witness: witness)
        )

        let outcome = try await processor.process(
            snapshot: snapshot,
            sourceApp: CaptureTestSupport.safari,
            at: base
        )
        let registerID = try #require(outcome.registerID)
        let register = try #require(try store.register(id: registerID))
        let metadata = try #require(register.localMetadata)
        #expect(metadata.storageMode == .storeCopies)
        #expect(metadata.files.map(\.displayName) == ["Folder", "doc.txt"])
        #expect(metadata.files.map(\.itemIndex) == [0, 1])
        #expect(metadata.files.map(\.representationIndex) == [0, 0])
        #expect(metadata.files.map(\.elementIndex) == [0, 0])
        #expect(metadata.managedByteCount == 300 + 40 + 120)
        #expect(bookmarks.creationMainThreadFlags.isEmpty)
        #expect(!register.isSyncEligible)

        let observations = managed.recorded
        let operations = observations.map(\.operation)
        #expect(operations.filter { $0 == .makeStaging }.count == 1)
        #expect(operations.filter { if case .copy = $0 { true } else { false } }.count == 2)
        #expect(operations.filter { if case .byteCount = $0 { true } else { false } }.count == 2)
        #expect(operations.filter { $0 == .commit }.count == 1)
        #expect(observations.allSatisfy { !$0.isMainThread })
        #expect(observations.filter { $0.operation == .commit }.count == 1)

        let managedChildren = try FileManager.default.contentsOfDirectory(
            at: managed.rootURL,
            includingPropertiesForKeys: nil
        )
        #expect(managedChildren.count == 1)
        #expect(!managedChildren[0].lastPathComponent.hasPrefix(".staging-"))
        for fileMetadata in metadata.files {
            guard case .managedCopy(let relativePath) = fileMetadata.kind else {
                Issue.record("Expected managed copy")
                continue
            }
            let url = managed.url(forRelativePath: relativePath)
            #expect(FileManager.default.fileExists(atPath: url.path))
        }
        let savedFolder = managed.url(
            forRelativePath: {
                guard case .managedCopy(let relativePath) = metadata.files[0].kind else {
                    return ""
                }
                return relativePath
            }()
        )
        #expect(
            try Data(contentsOf: savedFolder.appendingPathComponent("deep/nested.bin")) == nested
        )
        #expect(
            try Data(contentsOf: savedFolder.appendingPathComponent("other.bin")) == nestedTwo
        )
        let savedFile = managed.url(
            forRelativePath: {
                guard case .managedCopy(let relativePath) = metadata.files[1].kind else {
                    return ""
                }
                return relativePath
            }()
        )
        #expect(try Data(contentsOf: savedFile) == fileBytes)

        let events = witness.recorded
        #expect(events.contains { $0.phase == .prepare })
        #expect(events.contains { $0.phase == .finalize })
        #expect(events.allSatisfy { !$0.isMainActor })
        #expect(witness.inputs.map(\.mode) == [.storeCopies])
    }

    @Test func metadataPreservesOrderInStoreCopiesMode() async throws {
        let root = try FileTestFixtures.makeTempDirectory()
        let (snapshot, urls) = try orderedSnapshot(in: root)
        let managed = ManagedFileStore(
            rootURL: root.appendingPathComponent("managed", isDirectory: true)
        )
        let service = LocalFileReferenceService(
            bookmarks: FakeBookmarkProvider(),
            managed: managed
        )
        let store = try makeStore()
        let processor = makeProcessor(store: store, service: service, mode: .storeCopies)

        let outcome = try await processor.process(
            snapshot: snapshot,
            sourceApp: CaptureTestSupport.safari,
            at: base
        )
        let registerID = try #require(outcome.registerID)
        let metadata = try #require(try store.register(id: registerID)?.localMetadata)
        #expect(
            metadata.files.map { [$0.itemIndex, $0.representationIndex, $0.elementIndex] }
                == [
                    [0, 0, 0],
                    [0, 2, 0],
                    [0, 2, 1],
                    [1, 0, 0],
                    [1, 1, 0],
                ]
        )
        #expect(metadata.files.map(\.displayName) == urls.map(\.lastPathComponent))
        let expectedBytes = urls.map { (try? Data(contentsOf: $0).count) ?? 0 }
        #expect(metadata.files.map(\.managedByteCount) == expectedBytes)
        for (index, file) in metadata.files.enumerated() {
            guard case .managedCopy(let relativePath) = file.kind else {
                Issue.record("Expected managed copy")
                continue
            }
            #expect(relativePath.hasSuffix("/\(index)/\(urls[index].lastPathComponent)"))
            #expect(try Data(contentsOf: managed.url(forRelativePath: relativePath))
                == (try Data(contentsOf: urls[index])))
        }
    }

    @Test func stagingFailureBeforeFirstFileLeavesNoArtifactsOrRegister() async throws {
        let root = try FileTestFixtures.makeTempDirectory()
        let file = try FileTestFixtures.writeFile("first.txt", in: root)
        let snapshot = FileTestFixtures.snapshot(files: [file])
        let managed = RecordingManagedFileStore(
            rootURL: root.appendingPathComponent("managed", isDirectory: true)
        )
        managed.failMakeStaging = true
        let service = LocalFileReferenceService(
            bookmarks: FakeBookmarkProvider(),
            managed: managed
        )
        let store = try makeStore()
        let processor = makeProcessor(store: store, service: service, mode: .storeCopies)

        let outcome = try await processor.process(
            snapshot: snapshot,
            sourceApp: CaptureTestSupport.safari,
            at: base
        )
        #expect(outcome == .skipped(.storageFailed))
        #expect(try store.registers().isEmpty)
        let firstOperations = managed.recorded.map(\.operation)
        #expect(firstOperations.first == .makeStaging)
        #expect(firstOperations.contains { if case .delete = $0 { true } else { false } })
        #expect(FileManager.default.fileExists(atPath: managed.rootURL.path) == false)

        managed.failMakeStaging = false
        managed.failCopyIndex = 0
        let secondOutcome = try await processor.process(
            snapshot: snapshot,
            sourceApp: CaptureTestSupport.safari,
            at: base.addingTimeInterval(1)
        )
        #expect(secondOutcome == .skipped(.storageFailed))
        #expect(try store.registers().isEmpty)
        #expect(try FileManager.default.contentsOfDirectory(atPath: managed.rootURL.path).isEmpty)
    }

    @Test func stagingFailureBetweenFilesAndDuringByteCountingCleansEveryStagedArtifact()
        async throws
    {
        let root = try FileTestFixtures.makeTempDirectory()
        let files = try (1...3).map {
            try FileTestFixtures.writeFile("file\($0).txt", in: root)
        }
        let snapshot = FileTestFixtures.snapshot(files: files)

        for failure in ["copy-between", "byte-count"] {
            let managed = RecordingManagedFileStore(
                rootURL: root.appendingPathComponent("managed-\(failure)", isDirectory: true)
            )
            if failure == "copy-between" {
                managed.failCopyIndex = 1
            } else {
                managed.failByteCountIndex = 1
            }
            let service = LocalFileReferenceService(
                bookmarks: FakeBookmarkProvider(),
                managed: managed
            )
            let store = try makeStore()
            let processor = makeProcessor(store: store, service: service, mode: .storeCopies)
            let outcome = try await processor.process(
                snapshot: snapshot,
                sourceApp: CaptureTestSupport.safari,
                at: base
            )
            #expect(outcome == .skipped(.storageFailed))
            #expect(try store.registers().isEmpty)
            #expect(try FileManager.default.contentsOfDirectory(atPath: managed.rootURL.path).isEmpty)
            let operations = managed.recorded.map(\.operation)
            #expect(operations.contains(.commit) == false)
            let stagingDeletes = operations.filter {
                if case .delete = $0 { true } else { false }
            }
            #expect(stagingDeletes.count >= 1)
        }
    }

    @Test func bookmarkFailureAfterEarlierFilesSkipsWithoutPartialMetadata() async throws {
        let root = try FileTestFixtures.makeTempDirectory()
        let files = try (1...3).map {
            try FileTestFixtures.writeFile("file\($0).txt", in: root)
        }
        let bookmarks = FakeBookmarkProvider()
        bookmarks.failCreationOnIndex = 1
        let managed = RecordingManagedFileStore(
            rootURL: root.appendingPathComponent("managed", isDirectory: true)
        )
        let service = LocalFileReferenceService(bookmarks: bookmarks, managed: managed)
        let store = try makeStore()
        let processor = makeProcessor(store: store, service: service, mode: .reference)
        let outcome = try await processor.process(
            snapshot: FileTestFixtures.snapshot(files: files),
            sourceApp: CaptureTestSupport.safari,
            at: base
        )
        #expect(outcome == .skipped(.storageFailed))
        #expect(try store.registers().isEmpty)
        #expect(bookmarks.creationMainThreadFlags == [false, false])
        #expect(managed.recorded.isEmpty)
    }

    @Test func finalizationFailureCleansStagingAndAdmitsNoPartialRegister() async throws {
        let root = try FileTestFixtures.makeTempDirectory()
        let file = try FileTestFixtures.writeFile("doc.txt", in: root)
        let managed = RecordingManagedFileStore(
            rootURL: root.appendingPathComponent("managed", isDirectory: true)
        )
        managed.failCommit = true
        let service = LocalFileReferenceService(
            bookmarks: FakeBookmarkProvider(),
            managed: managed
        )
        let witness = FilePreparationExecutorWitness()
        let store = try makeStore()
        let processor = makeProcessor(
            store: store,
            service: service,
            mode: .storeCopies,
            filePreparation: ExecutorWitnessFilePreparation(base: service, witness: witness)
        )
        let outcome = try await processor.process(
            snapshot: FileTestFixtures.snapshot(files: [file]),
            sourceApp: CaptureTestSupport.safari,
            at: base
        )
        #expect(outcome == .skipped(.storageFailed))
        #expect(try store.registers().isEmpty)
        #expect(try FileManager.default.contentsOfDirectory(atPath: managed.rootURL.path).isEmpty)
        let events = witness.recorded
        #expect(events.contains { $0.phase == .finalize && $0.boundary == .exit })
        #expect(events.contains { $0.phase == .discardStaged })
        #expect(events.allSatisfy { !$0.isMainActor })
    }

    @Test func finalizationFailurePreservesPreExistingManagedGroup() async throws {
        let root = try FileTestFixtures.makeTempDirectory()
        let file = try FileTestFixtures.writeFile("new.txt", in: root, bytes: Data("new".utf8))
        let managed = ManagedFileStore(
            rootURL: root.appendingPathComponent("managed", isDirectory: true)
        )
        let groupID = UUID()
        let existingGroup = managed.groupURL(for: groupID)
        try FileManager.default.createDirectory(at: existingGroup, withIntermediateDirectories: true)
        let valid = existingGroup.appendingPathComponent("valid.txt")
        try Data("keep me".utf8).write(to: valid)
        let service = LocalFileReferenceService(
            bookmarks: FakeBookmarkProvider(),
            managed: managed
        )

        let staged = try await service.prepare(
            FileCapturePreparationInput(
                snapshot: FileTestFixtures.snapshot(files: [file]),
                mode: .storeCopies,
                groupID: groupID
            )
        )
        #expect(FileManager.default.fileExists(atPath: managed.stagingURL(for: groupID).path))
        do {
            _ = try await service.finalize(staged)
            Issue.record("Expected finalization collision to fail")
        } catch {}
        #expect(try Data(contentsOf: valid) == Data("keep me".utf8))
        #expect(!FileManager.default.fileExists(atPath: managed.stagingURL(for: groupID).path))
        #expect(
            try FileManager.default.contentsOfDirectory(atPath: managed.rootURL.path)
                == [groupID.uuidString]
        )
    }

    @Test func failedCanonicalSaveDeletesOnlyCommittedCaptureAndPreservesValidFiles()
        async throws
    {
        let root = try FileTestFixtures.makeTempDirectory()
        let firstFile = try FileTestFixtures.writeFile(
            "first.txt",
            in: root,
            bytes: Data("first bytes".utf8)
        )
        let secondFile = try FileTestFixtures.writeFile(
            "second.txt",
            in: root,
            bytes: Data("second bytes".utf8)
        )
        let store = try makeStore()
        let harness = try FileCaptureHarness(
            storageMode: .storeCopies,
            store: store
        )
        let firstID = try #require(
            (await harness.copySnapshot(FileTestFixtures.snapshot(files: [firstFile])))?.registerID
        )
        let firstRegister = try #require(try store.register(id: firstID))
        let firstMetadata = try #require(firstRegister.localMetadata)
        guard case .managedCopy(let firstRelativePath) = firstMetadata.files[0].kind else {
            Issue.record("Expected managed copy")
            return
        }
        let firstURL = harness.managedStore.url(forRelativePath: firstRelativePath)
        #expect(try Data(contentsOf: firstURL) == Data("first bytes".utf8))
        #expect(harness.managedChildren.count == 1)

        store.injectedSaveFailure = FilePreparationInjectedError.failed
        let failed = await harness.copySnapshot(
            FileTestFixtures.snapshot(files: [secondFile]),
            at: base.addingTimeInterval(1)
        )
        #expect(failed == .skipped(.storageFailed))
        #expect(try store.registers().map(\.id) == [firstID])
        #expect(try Data(contentsOf: firstURL) == Data("first bytes".utf8))
        #expect(harness.managedChildren.count == 1)
        #expect(harness.managedChildren[0].lastPathComponent == firstRelativePath.split(separator: "/").first.map(String.init))
    }

    @Test func overCapDiscardsStagedCopiesOffMainActorWithNoOrphans() async throws {
        let root = try FileTestFixtures.makeTempDirectory()
        let folder = root.appendingPathComponent("BigFolder", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try FileTestFixtures.writeFile(
            "nested/payload.bin",
            in: folder,
            bytes: Data(repeating: 9, count: 5_000)
        )
        let managed = RecordingManagedFileStore(
            rootURL: root.appendingPathComponent("managed", isDirectory: true)
        )
        let service = LocalFileReferenceService(
            bookmarks: FakeBookmarkProvider(),
            managed: managed
        )
        let witness = FilePreparationExecutorWitness()
        let store = try makeStore()
        let processor = makeProcessor(
            store: store,
            service: service,
            mode: .storeCopies,
            byteCap: 2_048,
            filePreparation: ExecutorWitnessFilePreparation(base: service, witness: witness)
        )
        let outcome = try await processor.process(
            snapshot: FileTestFixtures.snapshot(files: [folder]),
            sourceApp: CaptureTestSupport.safari,
            at: base
        )
        #expect(outcome == .skipped(.tooLarge))
        #expect(try store.registers().isEmpty)
        #expect(try FileManager.default.contentsOfDirectory(atPath: managed.rootURL.path).isEmpty)
        let operations = managed.recorded.map(\.operation)
        #expect(!operations.contains(.commit))
        #expect(operations.contains { if case .byteCount = $0 { true } else { false } })
        let events = witness.recorded
        #expect(events.contains { $0.phase == .prepare })
        #expect(events.contains { $0.phase == .discardStaged })
        #expect(!events.contains { $0.phase == .finalize })
        #expect(events.allSatisfy { !$0.isMainActor })
    }

    @Test func cancellationBeforePrepareAndAfterStagingCleansWithoutAdmission() async throws {
        let root = try FileTestFixtures.makeTempDirectory()
        let file = try FileTestFixtures.writeFile("doc.txt", in: root)
        let snapshot = FileTestFixtures.snapshot(files: [file])

        let preCancelledManaged = RecordingManagedFileStore(
            rootURL: root.appendingPathComponent("managed-precancelled", isDirectory: true)
        )
        let preCancelledService = LocalFileReferenceService(
            bookmarks: FakeBookmarkProvider(),
            managed: preCancelledManaged
        )
        let preCancelledStore = try makeStore()
        let preCancelledProcessor = makeProcessor(
            store: preCancelledStore,
            service: preCancelledService,
            mode: .storeCopies,
            filePreparation: PreCancelledFilePreparation(base: preCancelledService)
        )
        let preCancelledOutcome = try await Task {
            try await preCancelledProcessor.process(
                snapshot: snapshot,
                sourceApp: CaptureTestSupport.safari,
                at: base
            )
        }.value
        #expect(preCancelledOutcome == .skipped(.storageFailed))
        #expect(try preCancelledStore.registers().isEmpty)
        #expect(preCancelledManaged.recorded.isEmpty)

        let afterPrepareManaged = RecordingManagedFileStore(
            rootURL: root.appendingPathComponent("managed-after-prepare", isDirectory: true)
        )
        let afterPrepareService = LocalFileReferenceService(
            bookmarks: FakeBookmarkProvider(),
            managed: afterPrepareManaged
        )
        let witness = FilePreparationExecutorWitness()
        let afterPrepareStore = try makeStore()
        let afterPrepareProcessor = makeProcessor(
            store: afterPrepareStore,
            service: afterPrepareService,
            mode: .storeCopies,
            filePreparation: CancellingAfterPrepareFilePreparation(
                base: ExecutorWitnessFilePreparation(base: afterPrepareService, witness: witness)
            )
        )
        let afterPrepareOutcome = try await Task {
            try await afterPrepareProcessor.process(
                snapshot: snapshot,
                sourceApp: CaptureTestSupport.safari,
                at: base
            )
        }.value
        #expect(afterPrepareOutcome == .skipped(.storageFailed))
        #expect(try afterPrepareStore.registers().isEmpty)
        #expect(
            try FileManager.default.contentsOfDirectory(
                atPath: afterPrepareManaged.rootURL.path
            ).isEmpty
        )
        #expect(afterPrepareManaged.recorded.map(\.operation).contains(.commit) == false)
        #expect(witness.recorded.contains { $0.phase == .discardStaged })
    }

    @Test func referenceModeCapIgnoresTargetFileContentsAndStoreCopiesUsesMetadata()
        async throws
    {
        let root = try FileTestFixtures.makeTempDirectory()
        let big = Data(repeating: 5, count: 100_000)
        let file = try FileTestFixtures.writeFile("large.bin", in: root, bytes: big)
        let store = try makeStore()
        let referenceService = LocalFileReferenceService(
            bookmarks: FakeBookmarkProvider(),
            managed: ManagedFileStore(rootURL: root.appendingPathComponent("ref-managed"))
        )
        let referenceProcessor = makeProcessor(
            store: store,
            service: referenceService,
            mode: .reference,
            byteCap: 4_096
        )
        let outcome = try await referenceProcessor.process(
            snapshot: FileTestFixtures.snapshot(files: [file]),
            sourceApp: CaptureTestSupport.safari,
            at: base
        )
        let registerID = try #require(outcome.registerID)
        let register = try #require(try store.register(id: registerID))
        #expect(register.localMetadata?.managedByteCount == 0)
        #expect(register.localMetadata?.storageMode == .reference)
        #expect(RegisterByteAccounting.persistedBytes(for: register) <= 4_096)

        let copiesService = LocalFileReferenceService(
            bookmarks: FakeBookmarkProvider(),
            managed: ManagedFileStore(rootURL: root.appendingPathComponent("copies-managed"))
        )
        let copiesStore = try makeStore()
        let copiesProcessor = makeProcessor(
            store: copiesStore,
            service: copiesService,
            mode: .storeCopies,
            byteCap: 4_096
        )
        let copiesOutcome = try await copiesProcessor.process(
            snapshot: FileTestFixtures.snapshot(files: [file]),
            sourceApp: CaptureTestSupport.safari,
            at: base
        )
        #expect(copiesOutcome == .skipped(.tooLarge))
    }

    @Test func failingFinalizeSeamStillCleansStagedFiles() async throws {
        let root = try FileTestFixtures.makeTempDirectory()
        let file = try FileTestFixtures.writeFile("doc.txt", in: root)
        let managed = RecordingManagedFileStore(
            rootURL: root.appendingPathComponent("managed", isDirectory: true)
        )
        let service = LocalFileReferenceService(
            bookmarks: FakeBookmarkProvider(),
            managed: managed
        )
        let store = try makeStore()
        let processor = makeProcessor(
            store: store,
            service: service,
            mode: .storeCopies,
            filePreparation: FailingFinalizeFilePreparation(base: service)
        )
        let outcome = try await processor.process(
            snapshot: FileTestFixtures.snapshot(files: [file]),
            sourceApp: CaptureTestSupport.safari,
            at: base
        )
        #expect(outcome == .skipped(.storageFailed))
        #expect(try store.registers().isEmpty)
        #expect(try FileManager.default.contentsOfDirectory(atPath: managed.rootURL.path).isEmpty)
    }
}
