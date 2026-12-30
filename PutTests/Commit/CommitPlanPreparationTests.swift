import AppKit
import Foundation
import Testing

@testable import Put

nonisolated func testIsMainThread() -> Bool {
    Thread.isMainThread
}

nonisolated func requireSendable<T: Sendable>(_ value: T) -> T {
    value
}

/// Test planning witness that holds every preparation independently and records
/// which executor entered the nonisolated asynchronous planning interface.
nonisolated final class GatedCommitPlanner: CommitPlanning, @unchecked Sendable {
    private let lock = NSLock()
    private var pending: [Int: CheckedContinuation<CommitPlan?, Never>] = [:]
    private var waiters: [Int: [CheckedContinuation<Void, Never>]] = [:]
    private var requests: [CommitPlanRequest] = []
    private var entryWasMainThread: [Bool] = []

    @concurrent
    func prepare(_ request: CommitPlanRequest) async -> CommitPlan? {
        let index: Int = lock.withLock {
            let index = requests.count
            requests.append(request)
            entryWasMainThread.append(testIsMainThread())
            return index
        }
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

    func finish(_ index: Int = 0, with plan: CommitPlan?) {
        let continuation: CheckedContinuation<CommitPlan?, Never>? = lock.withLock {
            pending.removeValue(forKey: index)
        }
        guard let continuation else {
            Issue.record("No planning preparation is pending at index \(index)")
            return
        }
        continuation.resume(returning: plan)
    }

    func request(at index: Int = 0) -> CommitPlanRequest? {
        lock.withLock { requests.indices.contains(index) ? requests[index] : nil }
    }

    func enteredOnMainThread(at index: Int = 0) -> Bool? {
        lock.withLock {
            entryWasMainThread.indices.contains(index) ? entryWasMainThread[index] : nil
        }
    }
}

nonisolated final class MainActorFileReferenceSpy: FileReferenceServicing, @unchecked Sendable {
    var resolved: PasteboardSnapshot?
    private(set) var resolvedSnapshotCalls = 0
    private(set) var resolvedOnMainThreads: [Bool] = []

    @concurrent
    func prepare(_ input: FileCapturePreparationInput) async throws -> StagedFileCapture {
        Issue.record("Unexpected file capture preparation")
        throw FileReferenceError.storageFailed
    }

    @concurrent
    func finalize(_ staged: StagedFileCapture) async throws -> FinalizedFileCapture {
        Issue.record("Unexpected file capture finalization")
        throw FileReferenceError.storageFailed
    }

    @concurrent
    func discardStaged(_ staged: StagedFileCapture) async {}

    @concurrent
    func discardFinalized(_ finalized: FinalizedFileCapture) async {}

    func missingReferences(for register: RegisterSnapshot) -> [MissingFileReference] {
        []
    }

    func resolvedSnapshot(for register: RegisterSnapshot) -> PasteboardSnapshot? {
        resolvedSnapshotCalls += 1
        resolvedOnMainThreads.append(testIsMainThread())
        return resolved
    }

    @MainActor
    @discardableResult
    func relink(
        registerID: UUID,
        referenceIndex: Int,
        to url: URL,
        in store: any PutStore
    ) throws -> RegisterSnapshot {
        Issue.record("Unexpected relink")
        throw FileReferenceError.storageFailed
    }
}

struct CommitPlanPreparationTests {
    private let base = CaptureTestSupport.baseTime

    private func register(
        id: UUID = UUID(),
        kind: RegisterKind = .text,
        snapshot: PasteboardSnapshot?,
        text: String? = "Clip",
        localMetadata: LocalRegisterMetadata? = nil
    ) throws -> RegisterSnapshot {
        RegisterSnapshot(
            id: id,
            putboardID: PutboardIdentifiers.clipboardHistory,
            kind: kind,
            text: text,
            snapshotPayload: try snapshot.map { try JSONEncoder().encode($0) },
            localMetadataPayload: try localMetadata.map { try JSONEncoder().encode($0) },
            isSyncEligible: kind.supportsSync,
            captureTime: base,
            entryTime: base,
            updatedAt: base
        )
    }

    private func copiedPlan(
        for register: RegisterSnapshot,
        snapshot: PasteboardSnapshot,
        plainTextOnly: Bool = false
    ) -> CommitPlan {
        CommitPlan(
            registerID: register.id,
            pasteboardSnapshot: snapshot,
            isPlainTextOnly: plainTextOnly,
            action: .copyOnly(.copyOnly)
        )
    }

    @Test func plannerPreparesEquivalentSendablePlansForEveryKindAndPlainProjection() async throws {
        let textSnapshot = PasteboardSnapshot.plainText("Hello")
        let richSnapshot = PasteboardSnapshot(items: [
            PasteboardItemSnapshot(representations: [
                PasteboardRepresentationSnapshot(
                    type: PasteboardTypeName.rtf, data: Data("rtf".utf8)),
                PasteboardRepresentationSnapshot(
                    type: PasteboardTypeName.utf8PlainText, data: Data("Hello rich".utf8)),
                PasteboardRepresentationSnapshot(
                    type: PasteboardTypeName.html, data: Data("<b>Hello rich</b>".utf8)),
            ])
        ])
        let linkSnapshot = PasteboardSnapshot(items: [
            PasteboardItemSnapshot(representations: [
                PasteboardRepresentationSnapshot(
                    type: PasteboardTypeName.url, data: Data("https://example.com/a".utf8)),
                PasteboardRepresentationSnapshot(
                    type: PasteboardTypeName.utf8PlainText,
                    data: Data("https://example.com/a".utf8)),
            ])
        ])
        let imageSnapshot = PasteboardSnapshot(items: [
            PasteboardItemSnapshot(representations: [
                PasteboardRepresentationSnapshot(
                    type: PasteboardTypeName.png, data: Data([0x89, 0x50, 0x4e, 0x47]))
            ])
        ])
        let fileSnapshot = PasteboardSnapshot(items: [
            PasteboardItemSnapshot(representations: [
                PasteboardRepresentationSnapshot(
                    type: PasteboardTypeName.fileURL,
                    data: Data("file:///tmp/report.pdf".utf8)),
                PasteboardRepresentationSnapshot(
                    type: PasteboardTypeName.utf8PlainText, data: Data("report.pdf".utf8)),
            ])
        ])
        let mixedSnapshot = PasteboardSnapshot(items: [
            PasteboardItemSnapshot(representations: [
                PasteboardRepresentationSnapshot(
                    type: PasteboardTypeName.utf8PlainText, data: Data("first".utf8)),
                PasteboardRepresentationSnapshot(
                    type: "com.example.opaque", data: Data([1, 2, 3])),
            ]),
            PasteboardItemSnapshot(representations: [
                PasteboardRepresentationSnapshot(
                    type: PasteboardTypeName.png, data: Data([0x89, 0x50])),
                PasteboardRepresentationSnapshot(
                    type: PasteboardTypeName.utf8PlainText, data: Data("second".utf8)),
            ]),
        ])

        let cases: [(RegisterKind, PasteboardSnapshot, String, String?)] = [
            (.text, textSnapshot, "Hello", "Hello"),
            (.richText, richSnapshot, "Hello rich", "Hello rich"),
            (.link, linkSnapshot, "https://example.com/a", "https://example.com/a"),
            (.image, imageSnapshot, "Image", nil),
            (.files, fileSnapshot, "/tmp/report.pdf", "/tmp/report.pdf"),
            (.text, mixedSnapshot, "first\nsecond", "first\nsecond"),
        ]

        for (kind, snapshot, text, projection) in cases {
            let register = try register(kind: kind, snapshot: snapshot, text: text)

            let full = requireSendable(
                try #require(await CommitPlanner.plan(for: register))
            )
            #expect(
                full
                    == CommitPlan(
                        registerID: register.id,
                        pasteboardSnapshot: snapshot,
                        isPlainTextOnly: false,
                        action: .copyOnly(.copyOnly)
                    )
            )

            let plain = requireSendable(
                try #require(await CommitPlanner.plan(for: register, plainTextOnly: true))
            )
            if let projection {
                #expect(plain.pasteboardSnapshot == .plainText(projection))
                #expect(plain.isPlainTextOnly)
            } else {
                #expect(plain.pasteboardSnapshot == snapshot)
                #expect(!plain.isPlainTextOnly)
            }
            #expect(plain.registerID == register.id)
            #expect(plain.action == .copyOnly(.copyOnly))
        }

        let legacy = try register(kind: .text, snapshot: nil, text: "Legacy")
        let legacyPlan = try #require(await CommitPlanner.plan(for: legacy, plainTextOnly: true))
        #expect(legacyPlan.pasteboardSnapshot == .plainText("Legacy"))
        #expect(legacyPlan.isPlainTextOnly)
        #expect(legacyPlan.action == .copyOnly(.copyOnly))
    }

    @Test func preparationRunsOffMainActorThroughAsyncPlannerWitness() async throws {
        let planner = GatedCommitPlanner()
        let harness = try DirectPasteHarness(planner: planner)
        harness.accessibility.trusted = true
        harness.previousApp.frontmost = true
        let register = try DirectPasteFixture.register()

        let task = harness.commit(register)
        await planner.waitForRequest(0)

        #expect(planner.enteredOnMainThread(at: 0) == false)
        #expect(planner.request(at: 0)?.register.id == register.id)
        #expect(harness.pasteboard.writtenSnapshots.isEmpty)
        #expect(harness.accessibility.isTrustedCalls == 0)
        #expect(harness.previousApp.activateCalls == 0)
        #expect(harness.poster.postCount == 0)
        #expect(harness.presenter.specs.isEmpty)

        planner.finish(
            0,
            with: copiedPlan(for: register, snapshot: .plainText("Clip"))
        )
        await task.value

        #expect(harness.pasteboard.writtenSnapshots == [.plainText("Clip")])
        #expect(harness.pasteboard.writesOnMainThread.allSatisfy { $0 })
        #expect(harness.accessibility.isTrustedOnMainThreads.allSatisfy { $0 })
        #expect(harness.previousApp.activationsOnMainThread.allSatisfy { $0 })
        #expect(harness.poster.postsOnMainThread.allSatisfy { $0 })
        #expect(harness.poster.postCount == 1)
        #expect(harness.presenter.specs.isEmpty)
    }
    @Test func dismissalDuringPlanPreparationPreventsWriteActivationAndPaste() async throws {
        let planner = GatedCommitPlanner()
        let harness = try DirectPasteHarness(planner: planner)
        harness.accessibility.trusted = true
        harness.previousApp.frontmost = true
        let register = try DirectPasteFixture.register()

        let task = harness.commit(register)
        await planner.waitForRequest(0)
        harness.coordinator.cancelPendingCommit()
        #expect(task.isCancelled)

        planner.finish(
            0,
            with: copiedPlan(for: register, snapshot: .plainText("Clip"))
        )
        await task.value

        #expect(harness.pasteboard.writtenSnapshots.isEmpty)
        #expect(harness.accessibility.isTrustedCalls == 0)
        #expect(harness.accessibility.promptCalls == 0)
        #expect(harness.previousApp.activateCalls == 0)
        #expect(harness.poster.postCount == 0)
        #expect(harness.presenter.specs.isEmpty)
        #expect(!harness.dismissed)
    }

    @Test func replacementDuringPlanPreparationLetsOnlyLatestPlanWriteAndPost() async throws {
        let planner = GatedCommitPlanner()
        let harness = try DirectPasteHarness(planner: planner)
        harness.accessibility.trusted = true
        let firstApp = FakePreviousApp()
        firstApp.frontmost = true
        let latestApp = FakePreviousApp()
        latestApp.frontmost = true
        let firstRegister = try DirectPasteFixture.register(
            snapshot: .plainText("First"),
            text: "First"
        )
        let latestRegister = try DirectPasteFixture.register(
            snapshot: .plainText("Second"),
            text: "Second"
        )

        let firstTask = harness.commit(firstRegister, previousApp: firstApp)
        await planner.waitForRequest(0)
        let latestTask = harness.commit(latestRegister, previousApp: latestApp)
        await planner.waitForRequest(1)
        #expect(firstTask.isCancelled)

        planner.finish(
            0,
            with: copiedPlan(for: firstRegister, snapshot: .plainText("First"))
        )
        await firstTask.value
        #expect(harness.pasteboard.writtenSnapshots.isEmpty)
        #expect(firstApp.activateCalls == 0)
        #expect(latestApp.activateCalls == 0)
        #expect(harness.poster.postCount == 0)
        #expect(harness.presenter.specs.isEmpty)

        planner.finish(
            1,
            with: copiedPlan(for: latestRegister, snapshot: .plainText("Second"))
        )
        await latestTask.value
        #expect(harness.pasteboard.writtenSnapshots == [.plainText("Second")])
        #expect(firstApp.activateCalls == 0)
        #expect(latestApp.activateCalls == 1)
        #expect(harness.poster.postCount == 1)
        #expect(harness.presenter.specs.isEmpty)
    }

    @Test func staleCopyOnlyPlanAfterReplacementDoesNotWriteOrToast() async throws {
        let planner = GatedCommitPlanner()
        let harness = try DirectPasteHarness(planner: planner)
        harness.accessibility.trusted = false
        harness.accessibility.promptResult = false
        let firstRegister = try DirectPasteFixture.register(
            snapshot: .plainText("First"),
            text: "First"
        )
        let latestRegister = try DirectPasteFixture.register(
            snapshot: .plainText("Second"),
            text: "Second"
        )

        let firstTask = harness.commit(firstRegister)
        await planner.waitForRequest(0)
        let latestTask = harness.commit(latestRegister)
        await planner.waitForRequest(1)
        #expect(firstTask.isCancelled)

        planner.finish(
            0,
            with: copiedPlan(for: firstRegister, snapshot: .plainText("First"))
        )
        await firstTask.value
        #expect(harness.pasteboard.writtenSnapshots.isEmpty)
        #expect(harness.presenter.specs.isEmpty)
        #expect(harness.accessibility.isTrustedCalls == 0)

        planner.finish(
            1,
            with: copiedPlan(for: latestRegister, snapshot: .plainText("Second"))
        )
        await latestTask.value
        #expect(harness.pasteboard.writtenSnapshots == [.plainText("Second")])
        #expect(harness.presenter.specs == [.copyOnly])
        #expect(harness.accessibility.isTrustedCalls == 1)
    }

    @Test func trackedFilePreparationUsesExplicitMainActorResolutionHop() async throws {
        let originalURL = URL(fileURLWithPath: "/tmp/original.txt")
        let resolvedURL = URL(fileURLWithPath: "/tmp/resolved.txt")
        let storedSnapshot = PasteboardSnapshot(items: [
            PasteboardItemSnapshot(representations: [
                PasteboardRepresentationSnapshot(
                    type: PasteboardTypeName.fileURL,
                    data: Data(originalURL.absoluteString.utf8)
                ),
                PasteboardRepresentationSnapshot(
                    type: PasteboardTypeName.utf8PlainText,
                    data: Data("original.txt".utf8)
                ),
            ])
        ])
        let resolvedSnapshot = PasteboardSnapshot(items: [
            PasteboardItemSnapshot(representations: [
                PasteboardRepresentationSnapshot(
                    type: PasteboardTypeName.fileURL,
                    data: Data(resolvedURL.absoluteString.utf8)
                ),
                PasteboardRepresentationSnapshot(
                    type: PasteboardTypeName.utf8PlainText,
                    data: Data("resolved.txt".utf8)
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
                    displayName: "resolved.txt",
                    originalPath: originalURL.path,
                    kind: .securityScopedBookmark(Data([1, 2, 3]))
                )
            ]
        )
        let register = try register(
            kind: .files,
            snapshot: storedSnapshot,
            text: originalURL.path,
            localMetadata: metadata
        )
        let spy = MainActorFileReferenceSpy()
        spy.resolved = resolvedSnapshot

        let full = try #require(
            await CommitPlanner.plan(for: register, fileReferences: spy)
        )
        #expect(spy.resolvedSnapshotCalls == 1)
        #expect(spy.resolvedOnMainThreads == [true])
        #expect(full.pasteboardSnapshot == resolvedSnapshot)
        #expect(!full.isPlainTextOnly)

        let plain = try #require(
            await CommitPlanner.plan(
                for: register,
                plainTextOnly: true,
                fileReferences: spy
            )
        )
        #expect(spy.resolvedSnapshotCalls == 2)
        #expect(spy.resolvedOnMainThreads == [true, true])
        #expect(plain.pasteboardSnapshot == .plainText(resolvedURL.path))
        #expect(plain.isPlainTextOnly)

        spy.resolved = nil
        #expect(await CommitPlanner.plan(for: register, fileReferences: spy) == nil)
        #expect(await CommitPlanner.plan(for: register, fileReferences: nil) == nil)
    }

    @Test func accessibilityActivationPostingAndPasteboardWritesStayOnMainActor() async throws {
        let harness = try DirectPasteHarness()
        harness.accessibility.trusted = true
        harness.previousApp.frontmost = true
        let register = try DirectPasteFixture.register()

        await harness.commit(register).value

        #expect(harness.pasteboard.writesOnMainThread == [true])
        #expect(harness.accessibility.isTrustedOnMainThreads == [true])
        #expect(harness.previousApp.activationsOnMainThread == [true])
        #expect(harness.poster.postsOnMainThread == [true])
        #expect(harness.poster.postCount == 1)

        let promptHarness = try DirectPasteHarness()
        promptHarness.accessibility.trusted = false
        promptHarness.accessibility.promptResult = true
        promptHarness.previousApp.frontmost = true
        await promptHarness.commit(register).value

        #expect(promptHarness.pasteboard.writesOnMainThread == [true])
        #expect(promptHarness.accessibility.isTrustedOnMainThreads == [true])
        #expect(promptHarness.accessibility.promptsOnMainThreads == [true])
        #expect(promptHarness.previousApp.activationsOnMainThread == [true])
        #expect(promptHarness.poster.postsOnMainThread == [true])
    }

    @Test func overlayDismissalDuringPlanPreparationPreventsWriteAndPost() async throws {
        let planner = GatedCommitPlanner()
        let harness = try DirectPasteHarness(planner: planner)
        harness.accessibility.trusted = true
        harness.previousApp.frontmost = true
        let controller = OverlayController(
            store: OverlayStore(),
            menuController: AppMenuController(),
            commitExecutor: harness.commitExecutor,
            directPaste: harness.coordinator,
            previousAppTargetProvider: { _ in PreviousAppTarget(harness.previousApp) }
        )
        defer { controller.dismiss() }
        let register = try DirectPasteFixture.register()

        controller.present()
        let task = try #require(controller.commit(register))
        await planner.waitForRequest(0)
        controller.dismiss()
        #expect(task.isCancelled)

        planner.finish(
            0,
            with: copiedPlan(for: register, snapshot: .plainText("Clip"))
        )
        await task.value

        #expect(harness.pasteboard.writtenSnapshots.isEmpty)
        #expect(harness.accessibility.isTrustedCalls == 0)
        #expect(harness.previousApp.activateCalls == 0)
        #expect(harness.poster.postCount == 0)
        #expect(harness.presenter.specs.isEmpty)
        #expect(!harness.dismissed)
        #expect(!controller.store.isPresented)

        controller.present()
        let latestTask = try #require(controller.commit(register))
        await planner.waitForRequest(1)
        planner.finish(
            1,
            with: copiedPlan(for: register, snapshot: .plainText("Clip"))
        )
        await latestTask.value

        #expect(harness.pasteboard.writtenSnapshots == [.plainText("Clip")])
        #expect(harness.poster.postCount == 1)
        #expect(harness.presenter.specs.isEmpty)
        #expect(!controller.isOpen)
        #expect(!controller.store.isPresented)
    }

}
