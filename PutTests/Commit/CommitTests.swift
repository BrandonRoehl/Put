import Foundation
import Testing

@testable import Put

struct CommitTests {
    private func makeRegister(snapshot: PasteboardSnapshot?, text: String?) throws
        -> RegisterSnapshot
    {
        RegisterSnapshot(
            id: UUID(),
            registerBinID: RegisterBinIdentifiers.clipboardHistory,
            kind: .text,
            text: text,
            snapshotPayload: try snapshot.map { try JSONEncoder().encode($0) },
            isSyncEligible: true,
            captureTime: CaptureTestSupport.baseTime,
            entryTime: CaptureTestSupport.baseTime,
            updatedAt: CaptureTestSupport.baseTime
        )
    }

    @Test func plannerWritesFullSnapshotAndPlansCopyOnlyToast() async throws {
        let snapshot = CaptureTestSupport.snapshot(
            text: "Hello",
            extraRepresentations: [
                PasteboardRepresentationSnapshot(type: "public.rtf", data: Data("rtf".utf8))
            ]
        )
        let register = try makeRegister(snapshot: snapshot, text: "Hello")
        let plan = try #require(await CommitPlanner.plan(for: register))

        #expect(plan.registerID == register.id)
        #expect(plan.pasteboardSnapshot == snapshot)
        #expect(!plan.isPlainTextOnly)
        let expectedToast = ToastSpec.copyOnly(for: register)
        #expect(plan.action == .copyOnly(expectedToast))
        let toast = try #require(plan.toast)
        #expect(toast == expectedToast)
        #expect(toast.message == "Rich text put on system clipboard")
        #expect(toast.keycap == "⌘V")
        #expect(toast.fadeIn == 0.15)
        #expect(toast.hold == 2.0)
        #expect(toast.fadeOut == 0.3)
        #expect(abs(toast.totalDuration - 2.45) < 0.0001)
        #expect(toast.accessibilityAnnouncement.contains("Press Command V to paste"))
    }

    @Test func plannerFallsBackToPlainTextForRegisterWithoutSnapshotPayload() async throws {
        let register = try makeRegister(snapshot: nil, text: "Legacy text")
        let plan = try #require(await CommitPlanner.plan(for: register))
        #expect(plan.pasteboardSnapshot == .plainText("Legacy text"))
        #expect(plan.action == .copyOnly(.copyOnly))

        let empty = try makeRegister(snapshot: nil, text: nil)
        #expect(await CommitPlanner.plan(for: empty) == nil)
    }

    @Test func plainTextModePlansSingleTextRepresentation() async throws {
        let snapshot = CaptureTestSupport.snapshot(
            text: "Hello",
            extraRepresentations: [
                PasteboardRepresentationSnapshot(type: "public.rtf", data: Data("rtf".utf8))
            ]
        )
        let register = try makeRegister(snapshot: snapshot, text: "Hello")
        let plan = try #require(await CommitPlanner.plan(for: register, plainTextOnly: true))
        #expect(plan.isPlainTextOnly)
        #expect(plan.pasteboardSnapshot == .plainText("Hello"))
        #expect(plan.pasteboardSnapshot.items.first?.representations.count == 1)
    }

    @Test func executorWritesPasteboardRecordsExactChangeCountAndShowsToast() async throws {
        let pasteboard = FakePasteboard()
        pasteboard.changeCount = 41
        let presenter = FakeToastPresenter()
        var events: [String] = []
        presenter.onShow = { spec in events.append("toast:\(spec.message)") }

        let executor = CommitExecutor(
            pasteboard: pasteboard,
            toastPresenter: presenter,
            recordOwnWrite: { changeCount in
                events.append("own:\(changeCount)")
            }
        )
        let snapshot = PasteboardSnapshot.plainText("Commit me")
        let register = try makeRegister(snapshot: snapshot, text: "Commit me")
        let plan = try #require(await CommitPlanner.plan(for: register))

        let outcome = try executor.execute(plan) {
            events.append("beforeToast")
        }

        #expect(outcome.plan == plan)
        #expect(outcome.changeCount == 42)
        #expect(pasteboard.changeCount == 42)
        #expect(pasteboard.writtenSnapshots == [snapshot])
        #expect(pasteboard.snapshot == snapshot)
        #expect(presenter.specs == [.copyOnly])
        #expect(
            events == [
                "own:42",
                "beforeToast",
                "toast:Text put on system clipboard",
            ])
    }

    @Test func executorWriteFailureDoesNotRecordSuppressionOrShowToast() async throws {
        let pasteboard = FakePasteboard()
        pasteboard.writeError = .representationRejected("public.utf8-plain-text")
        let presenter = FakeToastPresenter()
        var recordedCounts: [Int] = []
        let executor = CommitExecutor(
            pasteboard: pasteboard,
            toastPresenter: presenter,
            recordOwnWrite: { recordedCounts.append($0) }
        )
        let register = try makeRegister(snapshot: .plainText("Fail"), text: "Fail")
        let plan = try #require(await CommitPlanner.plan(for: register))

        #expect(throws: PasteboardWriteError.representationRejected("public.utf8-plain-text")) {
            try executor.execute(plan)
        }
        #expect(recordedCounts.isEmpty)
        #expect(presenter.specs.isEmpty)
    }

    @Test func committedRegisterDoesNotRecaptureThroughMonitor() async throws {
        let harness = try CaptureHarness()
        harness.pasteboard.provide(.plainText("Captured"))
        let captured = await harness.monitor.pollOnce()
        let registerID = try #require(captured?.registerID)
        let register = try #require(try harness.store.register(id: registerID))

        let presenter = FakeToastPresenter()
        let executor = CommitExecutor(
            pasteboard: harness.pasteboard,
            toastPresenter: presenter,
            recordOwnWrite: { harness.monitor.recordOwnWrite(changeCount: $0) }
        )
        let plan = try #require(await CommitPlanner.plan(for: register))
        let outcome = try executor.execute(plan)

        #expect(outcome.changeCount == harness.pasteboard.changeCount)
        #expect(await harness.monitor.pollOnce() == .skipped(.ownWrite))
        #expect(try harness.store.registers().count == 1)

        harness.pasteboard.provide(.plainText("After commit"))
        #expect(try #require(await harness.monitor.pollOnce()).isCaptured)
        #expect(try harness.store.registers().count == 2)
    }
}
