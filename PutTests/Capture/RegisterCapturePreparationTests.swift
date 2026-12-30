import AppKit
import Foundation
import Testing

@testable import Put

private nonisolated final class PreparationExecutorWitness: @unchecked Sendable {
    private let lock = NSLock()
    private var entries: [(input: RegisterCapturePreparationInput, isMainActor: Bool)] = []
    private var exits: [Bool] = []

    func recordEntry(_ input: RegisterCapturePreparationInput, isMainActor: Bool) {
        lock.lock()
        entries.append((input, isMainActor))
        lock.unlock()
    }

    func recordExit(isMainActor: Bool) {
        lock.lock()
        exits.append(isMainActor)
        lock.unlock()
    }

    var entryCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return entries.count
    }

    var inputs: [RegisterCapturePreparationInput] {
        lock.lock()
        defer { lock.unlock() }
        return entries.map(\.input)
    }

    var enteredOnMainActor: [Bool] {
        lock.lock()
        defer { lock.unlock() }
        return entries.map(\.isMainActor)
    }

    var exitedOnMainActor: [Bool] {
        lock.lock()
        defer { lock.unlock() }
        return exits
    }
}

private nonisolated struct ExecutorWitnessPreparation: RegisterCapturePreparing {
    let base: any RegisterCapturePreparing
    let witness: PreparationExecutorWitness

    func prepare(
        _ input: RegisterCapturePreparationInput
    ) async -> RegisterCapturePreparationOutcome {
        let entryIsolation = #isolation
        witness.recordEntry(input, isMainActor: entryIsolation is MainActor)
        let outcome = await base.prepare(input)
        let exitIsolation = #isolation
        witness.recordExit(isMainActor: exitIsolation is MainActor)
        return outcome
    }
}

private nonisolated struct StorageFailingPreparation: RegisterCapturePreparing {
    func prepare(
        _ input: RegisterCapturePreparationInput
    ) async -> RegisterCapturePreparationOutcome {
        .storageFailed
    }
}

private actor PreparationGate {
    private var held = false
    private var holdWaiters: [CheckedContinuation<Void, Never>] = []
    private var releaseWaiter: CheckedContinuation<Void, Never>?

    func hold() async {
        held = true
        for waiter in holdWaiters {
            waiter.resume()
        }
        holdWaiters.removeAll()
        await withCheckedContinuation { continuation in
            releaseWaiter = continuation
        }
    }

    func waitUntilHeld() async {
        guard !held else { return }
        await withCheckedContinuation { continuation in
            holdWaiters.append(continuation)
        }
    }

    func release() {
        releaseWaiter?.resume()
        releaseWaiter = nil
    }
}

private nonisolated struct GatedPreparation: RegisterCapturePreparing {
    let base: any RegisterCapturePreparing
    let gate: PreparationGate

    func prepare(
        _ input: RegisterCapturePreparationInput
    ) async -> RegisterCapturePreparationOutcome {
        let outcome = await base.prepare(input)
        await gate.hold()
        return outcome
    }
}

struct RegisterCapturePreparationTests {
    @Test func cancelledPreparationReturnsStorageFailedWithoutAdmission() async throws {
        let task = Task {
            while !Task.isCancelled {
                await Task.yield()
            }
            return await RegisterCapturePreparer().prepare(
                RegisterCapturePreparationInput(snapshot: .plainText("Cancelled"))
            )
        }
        task.cancel()
        #expect(await task.value == .storageFailed)

        let gate = PreparationGate()
        let harness = try CaptureHarness(
            preparation: GatedPreparation(
                base: RegisterCapturePreparer(),
                gate: gate
            )
        )
        harness.pasteboard.provide(.plainText("Cancelled after preparation"))
        let pollTask = Task { await harness.monitor.pollOnce() }
        await gate.waitUntilHeld()
        pollTask.cancel()
        await gate.release()
        let outcome = await pollTask.value

        #expect(outcome == .skipped(.storageFailed))
        #expect(try harness.store.registers().isEmpty)
    }

    @Test func richPreparationRunsOffMainActorWithExactSnapshotFidelity() async throws {
        let attributed = NSAttributedString(
            string: "Styled capture",
            attributes: [
                .font: NSFont.boldSystemFont(ofSize: 15),
                .foregroundColor: NSColor.systemBlue,
            ]
        )
        let rtf = try #require(RichTextCodec.encode(attributed, type: .rtf))
        let html = try #require(RichTextCodec.encode(attributed, type: .html))
        let raw = PasteboardSnapshot(items: [
            PasteboardItemSnapshot(representations: [
                PasteboardRepresentationSnapshot(type: PasteboardTypeName.rtf, data: rtf),
                PasteboardRepresentationSnapshot(type: PasteboardTypeName.html, data: html),
                PasteboardRepresentationSnapshot(
                    type: PasteboardTypeName.utf8PlainText,
                    data: Data("Styled capture".utf8)
                ),
                PasteboardRepresentationSnapshot(
                    type: "com.example.opaque",
                    data: Data([9, 8, 7])
                ),
            ])
        ])

        let witness = PreparationExecutorWitness()
        let preparation = ExecutorWitnessPreparation(
            base: RegisterCapturePreparer(),
            witness: witness
        )
        let harness = try CaptureHarness(preparation: preparation)
        harness.pasteboard.provide(raw)

        let outcome = await harness.monitor.pollOnce()
        let registerID = try #require(outcome?.registerID)

        #expect(witness.entryCount == 1)
        #expect(witness.inputs == [RegisterCapturePreparationInput(snapshot: raw)])
        #expect(witness.enteredOnMainActor == [false])
        #expect(witness.exitedOnMainActor == [false])

        let enriched = raw.enrichingRichText()
        let register = try #require(try harness.store.register(id: registerID))
        #expect(register.kind == .richText)
        #expect(register.text == "Styled capture")
        #expect(register.capturedSnapshot == enriched)
        let payload = try #require(register.snapshotPayload)
        #expect(
            try JSONDecoder().decode(PasteboardSnapshot.self, from: payload) == enriched
        )
        #expect(
            register.capturedSnapshot?.items.first?.representations
                == raw.items.first?.representations
        )
        #expect(register.capturedSnapshot?.items.first?.richText?.hasInlineAttachments == false)
    }

    @Test func preparationClassifiesProjectsAndEncodesImmutableInput() async throws {
        let raw = PasteboardSnapshot(items: [
            PasteboardItemSnapshot(representations: [
                PasteboardRepresentationSnapshot(
                    type: PasteboardTypeName.url,
                    data: Data("https://example.com/path".utf8)
                ),
                PasteboardRepresentationSnapshot(
                    type: PasteboardTypeName.utf8PlainText,
                    data: Data("https://example.com/path".utf8)
                ),
            ]),
            PasteboardItemSnapshot(representations: [
                PasteboardRepresentationSnapshot(
                    type: PasteboardTypeName.utf8PlainText,
                    data: Data("second item".utf8)
                )
            ]),
        ])

        let outcome = await RegisterCapturePreparer().prepare(
            RegisterCapturePreparationInput(snapshot: raw)
        )
        guard case .prepared(let prepared) = outcome else {
            Issue.record("Expected prepared outcome, got \(outcome)")
            return
        }
        #expect(prepared.snapshot == raw)
        #expect(raw.items.first?.richText == nil)
        #expect(prepared.kind == .link)
        #expect(prepared.plainText == "https://example.com/path\nsecond item")
        #expect(
            try JSONDecoder().decode(PasteboardSnapshot.self, from: prepared.snapshotPayload)
                == raw
        )

        let unsupported = PasteboardSnapshot(items: [
            PasteboardItemSnapshot(representations: [
                PasteboardRepresentationSnapshot(
                    type: "com.example.unsupported",
                    data: Data([1, 2, 3])
                )
            ])
        ])
        #expect(
            await RegisterCapturePreparer().prepare(
                RegisterCapturePreparationInput(snapshot: unsupported)
            ) == .unsupported
        )
    }

    @Test func captureRulesAndSecureInputSkipBeforePreparationEntry() async throws {
        let witness = PreparationExecutorWitness()
        let harness = try CaptureHarness(
            preparation: ExecutorWitnessPreparation(
                base: RegisterCapturePreparer(),
                witness: witness
            )
        )

        harness.pasteboard.provide(
            CaptureTestSupport.markerSnapshot(
                text: "transient",
                marker: PasteboardTypeName.transientMarker
            )
        )
        #expect(await harness.monitor.pollOnce() == .skipped(.transient))

        harness.pasteboard.provide(
            CaptureTestSupport.markerSnapshot(
                text: "concealed",
                marker: PasteboardTypeName.concealedMarker
            )
        )
        #expect(await harness.monitor.pollOnce() == .skipped(.concealed))

        harness.pasteboard.provide(
            CaptureTestSupport.markerSnapshot(
                text: "generated",
                marker: PasteboardTypeName.autoGeneratedMarker
            )
        )
        #expect(await harness.monitor.pollOnce() == .skipped(.autoGenerated))

        harness.secureInput.isSecureInputEnabled = true
        harness.pasteboard.provide(.plainText("secure"))
        #expect(await harness.monitor.pollOnce() == .skipped(.secureInput))
        harness.secureInput.isSecureInputEnabled = false

        harness.sourceApps.app = SourceApp(
            bundleID: ExcludedApp.keychainAccess.bundleID,
            name: "Keychain Access"
        )
        harness.pasteboard.provide(.plainText("excluded"))
        #expect(
            await harness.monitor.pollOnce()
                == .skipped(.excludedApp(ExcludedApp.keychainAccess.bundleID))
        )
        #expect(witness.entryCount == 0)

        harness.sourceApps.app = CaptureTestSupport.safari
        harness.pasteboard.provide(.plainText("allowed"))
        #expect(try #require(await harness.monitor.pollOnce()).isCaptured)
        #expect(witness.entryCount == 1)
        #expect(witness.enteredOnMainActor == [false])
    }

    @Test func preparationStorageFailureSkipsWithoutAdmissionOrNotice() async throws {
        let harness = try CaptureHarness(preparation: StorageFailingPreparation())
        var outcomes: [CaptureOutcome] = []
        harness.monitor.onOutcome = { outcomes.append($0) }

        harness.pasteboard.provide(.plainText("encoding fails"))
        #expect(await harness.monitor.pollOnce() == .skipped(.storageFailed))
        #expect(try harness.store.registers().isEmpty)
        #expect(outcomes == [.skipped(.storageFailed)])
        #expect(harness.notices.specs.isEmpty)
    }

    @Test func preparationSuspendsBeforeMainActorAdmission() async throws {
        let gate = PreparationGate()
        let harness = try CaptureHarness(
            preparation: GatedPreparation(base: RegisterCapturePreparer(), gate: gate)
        )
        harness.pasteboard.provide(.plainText("held off main"))

        let pollTask = Task { await harness.monitor.pollOnce() }
        await gate.waitUntilHeld()
        #expect(try harness.store.registers().isEmpty)

        await gate.release()
        let outcome = await pollTask.value
        let registerID = try #require(outcome?.registerID)
        #expect(try harness.store.clipboardHistoryRegisters().map(\.id) == [registerID])
        #expect(try harness.store.register(id: registerID)?.text == "held off main")
    }

    @Test func changedPasteboardRetriesBeforePreparingNewestSnapshot() async throws {
        let witness = PreparationExecutorWitness()
        let harness = try CaptureHarness(
            preparation: ExecutorWitnessPreparation(
                base: RegisterCapturePreparer(),
                witness: witness
            )
        )
        let newest = PasteboardSnapshot(items: [
            PasteboardItemSnapshot(representations: [
                PasteboardRepresentationSnapshot(
                    type: "com.example.opaque",
                    data: Data("newest".utf8)
                ),
                PasteboardRepresentationSnapshot(
                    type: PasteboardTypeName.utf8PlainText,
                    data: Data("newest".utf8)
                ),
            ])
        ])
        harness.pasteboard.provide(.plainText("stale"))
        var raced = false
        harness.pasteboard.onRead = { [weak pasteboard = harness.pasteboard] in
            guard !raced else { return }
            raced = true
            pasteboard?.snapshot = newest
            pasteboard?.changeCount += 1
        }

        let outcome = await harness.monitor.pollOnce()
        let registerID = try #require(outcome?.registerID)
        #expect(harness.pasteboard.readCount == 2)
        #expect(witness.entryCount == 1)
        #expect(witness.inputs == [RegisterCapturePreparationInput(snapshot: newest)])
        #expect(witness.enteredOnMainActor == [false])
        #expect(try harness.store.register(id: registerID)?.capturedSnapshot == newest)
    }
}
