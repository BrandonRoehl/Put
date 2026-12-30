import Foundation
import Testing

@testable import Put

/// Sendable test adapter for the nonisolated commit file-resolution seam.
///
/// `@unchecked Sendable` invariant: all mutable state (requests, executor
/// records, gated continuations, and the configured result) is guarded by
/// `lock`. The resolver never touches MainActor UI or stores.
nonisolated final class FakeCommitFileResolver: CommitFileResolving, @unchecked Sendable {
    private let lock = NSLock()
    private var result: PasteboardSnapshot?
    private var gatesRequests: Bool
    private var pending: [Int: CheckedContinuation<PasteboardSnapshot?, Never>] = [:]
    private var waiters: [Int: [CheckedContinuation<Void, Never>]] = [:]
    private var recordedRequests: [RegisterSnapshot] = []
    private var entryWasMainThread: [Bool] = []

    init(result: PasteboardSnapshot? = nil, gate: Bool = false) {
        self.result = result
        self.gatesRequests = gate
    }

    func setResult(_ snapshot: PasteboardSnapshot?) {
        lock.withLock { result = snapshot }
    }

    func setGate(_ enabled: Bool) {
        lock.withLock { gatesRequests = enabled }
    }

    @concurrent
    func resolvedCommitSnapshot(for register: RegisterSnapshot) async -> PasteboardSnapshot? {
        let (index, shouldGate, immediate): (Int, Bool, PasteboardSnapshot?) = lock.withLock {
            let index = recordedRequests.count
            recordedRequests.append(register)
            entryWasMainThread.append(testIsMainThread())
            return (index, gatesRequests, result)
        }
        guard shouldGate else { return immediate }
        return await withCheckedContinuation { continuation in
            lock.withLock {
                pending[index] = continuation
                let observers = waiters.removeValue(forKey: index) ?? []
                observers.forEach { $0.resume() }
            }
        }
    }

    func waitForRequest(_ index: Int = 0) async {
        await withCheckedContinuation { continuation in
            let isPending: Bool = lock.withLock {
                if pending[index] != nil { return true }
                waiters[index, default: []].append(continuation)
                return false
            }
            if isPending {
                continuation.resume()
            }
        }
    }

    func finish(_ index: Int = 0, with snapshot: PasteboardSnapshot?) {
        let continuation: CheckedContinuation<PasteboardSnapshot?, Never>? = lock.withLock {
            pending.removeValue(forKey: index)
        }
        guard let continuation else {
            Issue.record("No file resolution is pending at index \(index)")
            return
        }
        continuation.resume(returning: snapshot)
    }

    var requests: [RegisterSnapshot] {
        lock.withLock { recordedRequests }
    }

    var enteredOnMainThread: [Bool] {
        lock.withLock { entryWasMainThread }
    }
}

struct CommitFileResolutionTests {
    private let base = CaptureTestSupport.baseTime

    private func trackedRegister(
        id: UUID = UUID(),
        originalURL: URL,
        bookmark: Data = Data([1, 2, 3])
    ) throws -> RegisterSnapshot {
        let snapshot = PasteboardSnapshot(items: [
            PasteboardItemSnapshot(representations: [
                PasteboardRepresentationSnapshot(
                    type: PasteboardTypeName.fileURL,
                    data: Data(originalURL.absoluteString.utf8)
                ),
                PasteboardRepresentationSnapshot(
                    type: PasteboardTypeName.utf8PlainText,
                    data: Data(originalURL.lastPathComponent.utf8)
                ),
            ])
        ])
        let metadata = LocalRegisterMetadata(
            storageMode: .reference,
            files: [
                FileReferenceMetadata(
                    itemIndex: 0,
                    representationIndex: 0,
                    elementIndex: 0,
                    displayName: originalURL.lastPathComponent,
                    originalPath: originalURL.path,
                    kind: .securityScopedBookmark(bookmark)
                )
            ]
        )
        return RegisterSnapshot(
            id: id,
            registerBinID: RegisterBinIdentifiers.clipboardHistory,
            kind: .files,
            text: originalURL.path,
            snapshotPayload: try JSONEncoder().encode(snapshot),
            localMetadataPayload: try JSONEncoder().encode(metadata),
            isSyncEligible: false,
            captureTime: base,
            entryTime: base,
            updatedAt: base
        )
    }

    private func mixedResolvedSnapshot(url: URL) -> PasteboardSnapshot {
        PasteboardSnapshot(items: [
            PasteboardItemSnapshot(representations: [
                PasteboardRepresentationSnapshot(
                    type: PasteboardTypeName.fileURL,
                    data: Data(url.absoluteString.utf8)
                ),
                PasteboardRepresentationSnapshot(
                    type: PasteboardTypeName.utf8PlainText,
                    data: Data("resolved.txt".utf8)
                ),
                PasteboardRepresentationSnapshot(
                    type: "com.example.opaque",
                    data: Data([1, 2, 3])
                ),
            ]),
            PasteboardItemSnapshot(representations: [
                PasteboardRepresentationSnapshot(
                    type: "com.example.other",
                    data: Data([9, 8, 7])
                ),
                PasteboardRepresentationSnapshot(
                    type: PasteboardTypeName.utf8PlainText,
                    data: Data("second item".utf8)
                ),
            ]),
        ])
    }

    @Test func resolvedSnapshotRunsOffMainActorThroughSendableFileResolver() async throws {
        let originalURL = URL(fileURLWithPath: "/tmp/original.txt")
        let resolvedURL = URL(fileURLWithPath: "/tmp/resolved.txt")
        let register = try trackedRegister(originalURL: originalURL)
        let resolved = mixedResolvedSnapshot(url: resolvedURL)
        let resolver = requireSendable(FakeCommitFileResolver(result: resolved))

        let full = try #require(
            await CommitPlanner.plan(for: register, fileReferences: resolver)
        )
        #expect(resolver.requests == [register])
        #expect(resolver.enteredOnMainThread == [false])
        #expect(full.registerID == register.id)
        #expect(full.pasteboardSnapshot == resolved)
        #expect(full.pasteboardSnapshot.items.count == 2)
        #expect(full.pasteboardSnapshot.items[0].representations.count == 3)
        #expect(full.pasteboardSnapshot.items[1].representations.count == 2)
        #expect(!full.isPlainTextOnly)
        #expect(full.action == .copyOnly(ToastSpec.copyOnly(for: register)))

        let plain = try #require(
            await CommitPlanner.plan(
                for: register,
                plainTextOnly: true,
                fileReferences: resolver
            )
        )
        #expect(resolver.requests.count == 2)
        #expect(resolver.enteredOnMainThread == [false, false])
        #expect(
            plain.pasteboardSnapshot
                == .plainText("/tmp/resolved.txt\nsecond item")
        )
        #expect(plain.isPlainTextOnly)

        #expect(await CommitPlanner.plan(for: register, fileReferences: nil) == nil)
    }

    @Test func trackedFileResolutionWritesValidatesAndPostsOnMainActor() async throws {
        let harness = try DirectPasteHarness()
        harness.accessibility.trusted = true
        harness.previousApp.frontmost = true
        let register = try trackedRegister(
            originalURL: URL(fileURLWithPath: "/tmp/original.txt")
        )
        let resolved = mixedResolvedSnapshot(url: URL(fileURLWithPath: "/tmp/resolved.txt"))
        let resolver = FakeCommitFileResolver(gate: true)

        let task = harness.commit(register, fileReferences: resolver)
        await resolver.waitForRequest(0)

        #expect(resolver.enteredOnMainThread == [false])
        #expect(harness.pasteboard.writtenSnapshots.isEmpty)
        #expect(harness.accessibility.isTrustedCalls == 0)
        #expect(harness.previousApp.activateCalls == 0)
        #expect(harness.poster.postCount == 0)
        #expect(harness.presenter.specs.isEmpty)

        resolver.finish(0, with: resolved)
        await task.value

        #expect(harness.pasteboard.writtenSnapshots == [resolved])
        #expect(harness.pasteboard.writesOnMainThread == [true])
        #expect(harness.accessibility.isTrustedOnMainThreads == [true])
        #expect(harness.previousApp.activationsOnMainThread == [true])
        #expect(harness.poster.postsOnMainThread == [true])
        #expect(harness.poster.postCount == 1)
        #expect(harness.presenter.specs == [ToastSpec.directPaste(for: register)])
        #expect(harness.dismissed)
    }

    @Test func dismissalDuringFileResolutionIsSilentAndPreventsAllSideEffects() async throws {
        let harness = try DirectPasteHarness()
        harness.accessibility.trusted = true
        harness.previousApp.frontmost = true
        let register = try trackedRegister(
            originalURL: URL(fileURLWithPath: "/tmp/original.txt")
        )
        let resolved = mixedResolvedSnapshot(url: URL(fileURLWithPath: "/tmp/resolved.txt"))
        let resolver = FakeCommitFileResolver(gate: true)

        let task = harness.commit(register, fileReferences: resolver)
        await resolver.waitForRequest(0)
        #expect(resolver.enteredOnMainThread == [false])

        harness.coordinator.cancelPendingCommit()
        #expect(task.isCancelled)

        resolver.finish(0, with: resolved)
        await task.value

        #expect(harness.pasteboard.writtenSnapshots.isEmpty)
        #expect(harness.accessibility.isTrustedCalls == 0)
        #expect(harness.accessibility.promptCalls == 0)
        #expect(harness.previousApp.activateCalls == 0)
        #expect(harness.poster.postCount == 0)
        #expect(harness.presenter.specs.isEmpty)
        #expect(!harness.dismissed)
    }

    @Test func replacementDuringFileResolutionLetsOnlyLatestSnapshotWriteAndPost() async throws {
        let harness = try DirectPasteHarness()
        harness.accessibility.trusted = true
        let firstApp = FakePreviousApp()
        firstApp.frontmost = true
        let latestApp = FakePreviousApp()
        latestApp.frontmost = true
        let firstRegister = try trackedRegister(
            originalURL: URL(fileURLWithPath: "/tmp/first.txt")
        )
        let latestRegister = try trackedRegister(
            originalURL: URL(fileURLWithPath: "/tmp/latest.txt")
        )
        let firstResolved = mixedResolvedSnapshot(
            url: URL(fileURLWithPath: "/tmp/first-resolved.txt"))
        let latestResolved = mixedResolvedSnapshot(
            url: URL(fileURLWithPath: "/tmp/latest-resolved.txt")
        )
        let resolver = FakeCommitFileResolver(gate: true)

        let firstTask = harness.commit(
            firstRegister,
            fileReferences: resolver,
            previousApp: firstApp
        )
        await resolver.waitForRequest(0)
        let latestTask = harness.commit(
            latestRegister,
            fileReferences: resolver,
            previousApp: latestApp
        )
        await resolver.waitForRequest(1)
        #expect(firstTask.isCancelled)
        #expect(resolver.enteredOnMainThread == [false, false])

        resolver.finish(0, with: firstResolved)
        await firstTask.value
        #expect(harness.pasteboard.writtenSnapshots.isEmpty)
        #expect(firstApp.activateCalls == 0)
        #expect(latestApp.activateCalls == 0)
        #expect(harness.poster.postCount == 0)
        #expect(harness.presenter.specs.isEmpty)

        resolver.finish(1, with: latestResolved)
        await latestTask.value
        #expect(harness.pasteboard.writtenSnapshots == [latestResolved])
        #expect(harness.pasteboard.writesOnMainThread == [true])
        #expect(firstApp.activateCalls == 0)
        #expect(latestApp.activateCalls == 1)
        #expect(harness.poster.postCount == 1)
        #expect(harness.presenter.specs == [ToastSpec.directPaste(for: latestRegister)])
    }

    @Test func missingOrUnresolvedFilesBlockCommitBeforeExecutorSideEffects() async throws {
        let harness = try DirectPasteHarness()
        harness.accessibility.trusted = true
        harness.previousApp.frontmost = true
        let register = try trackedRegister(
            originalURL: URL(fileURLWithPath: "/tmp/gone.txt")
        )
        let resolver = FakeCommitFileResolver(result: nil)

        await harness.commit(register, fileReferences: resolver).value

        #expect(resolver.requests == [register])
        #expect(resolver.enteredOnMainThread == [false])
        #expect(harness.pasteboard.writtenSnapshots.isEmpty)
        #expect(harness.accessibility.isTrustedCalls == 0)
        #expect(harness.previousApp.activateCalls == 0)
        #expect(harness.poster.postCount == 0)
        #expect(harness.presenter.specs.isEmpty)
        #expect(!harness.dismissed)
    }

    @Test func referenceResolutionPreservesMixedSnapshotAndBalancesAccessOffMainActor() async throws
    {
        let root = try FileTestFixtures.makeTempDirectory()
        let fileA = try FileTestFixtures.writeFile("a.txt", in: root, bytes: Data("A".utf8))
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
            try FileTestFixtures.legacyFilenamesItem(paths: [fileB.path, fileC.path]),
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
            await CommitPlanner.plan(for: register, fileReferences: harness.fileReferences)
        )
        #expect(plan.pasteboardSnapshot == snapshot)
        #expect(plan.pasteboardSnapshot.items.count == 3)
        #expect(plan.pasteboardSnapshot.items.map(\.representations.count) == [3, 1, 3])
        #expect(plan.pasteboardSnapshot.items[0].representations[2].data == opaque)
        #expect(plan.pasteboardSnapshot.items[2] == snapshot.items[2])

        #expect(harness.bookmarks.accessStarts == [fileA, fileB, fileC])
        #expect(harness.bookmarks.accessStops == [fileA, fileB, fileC])
        #expect(harness.bookmarks.accessStartOnMainThreads == [false, false, false])
        #expect(harness.bookmarks.accessStopOnMainThreads == [false, false, false])
    }

    @Test func deletedAndStaleReferenceBookmarksBlockOrResolveWithBalancedOffMainAccess()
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
            await CommitPlanner.plan(for: register, fileReferences: harness.fileReferences)
                == nil
        )
        #expect(harness.bookmarks.accessStarts.count == 1)
        #expect(harness.bookmarks.accessStops.count == 1)
        #expect(harness.bookmarks.accessStartOnMainThreads == [false])
        #expect(harness.bookmarks.accessStopOnMainThreads == [false])

        _ = try FileTestFixtures.writeFile("doc.txt", in: root)
        harness.bookmarks.entries[bookmark]?.isStale = true
        let plan = try #require(
            await CommitPlanner.plan(for: register, fileReferences: harness.fileReferences)
        )
        #expect(plan.pasteboardSnapshot == snapshot)
        #expect(harness.bookmarks.accessStarts.count == 2)
        #expect(harness.bookmarks.accessStops.count == 2)
        #expect(harness.bookmarks.accessStartOnMainThreads == [false, false])
        #expect(harness.bookmarks.accessStopOnMainThreads == [false, false])
    }

    @Test func managedCopyResolutionPreservesMixedSnapshotAndLocalOnlyEligibility() async throws {
        let root = try FileTestFixtures.makeTempDirectory()
        let fileA = try FileTestFixtures.writeFile("a.txt", in: root, bytes: Data("A".utf8))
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
            try FileTestFixtures.legacyFilenamesItem(paths: [fileB.path, fileC.path]),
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
            await CommitPlanner.plan(for: register, fileReferences: harness.fileReferences)
        )
        let resolved = plan.pasteboardSnapshot
        #expect(resolved.items.count == 3)
        #expect(resolved.items.map(\.representations.count) == [3, 1, 3])
        #expect(resolved.items[1].representations.first?.type == PasteboardTypeName.legacyFilenames)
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
        #expect(legacyPaths.allSatisfy { $0.hasPrefix(harness.managedStore.rootURL.path) })
        #expect(
            legacyPaths.map { URL(fileURLWithPath: $0).lastPathComponent } == [
                "legacy-one.txt", "legacy-two.txt",
            ])
        #expect(FileManager.default.fileExists(atPath: resolvedA.path))
    }

    private func firstBookmark(in register: RegisterSnapshot) -> Data? {
        guard case .securityScopedBookmark(let data)? = register.localMetadata?.files.first?.kind
        else {
            return nil
        }
        return data
    }
}
