import Foundation
import Testing

@testable import Put

@MainActor
struct CaptureTests {
    @Test func monitorUsesInjectedClockOnPollingLoop() async throws {
        let store = try StorageFixtures.makeStore()
        try store.savePutboard(.clipboardHistory(updatedAt: CaptureTestSupport.baseTime))
        let pasteboard = FakePasteboard()
        let clock = OneShotClipboardClock()
        let sourceApps = FakeFrontmostAppProvider()
        sourceApps.app = CaptureTestSupport.safari
        let processor = RegisterCaptureProcessor(
            store: store,
            rules: .standard,
            secureInput: FakeSecureInputProvider()
        )
        let monitor = ClipboardMonitor(
            pasteboard: pasteboard,
            clock: clock,
            sourceAppProvider: sourceApps,
            processor: processor
        )
        #expect(monitor.pollInterval == .milliseconds(400))

        monitor.start()
        pasteboard.provide(.plainText("Loop capture"))
        for _ in 0..<50 where try store.registers().isEmpty {
            await Task.yield()
        }
        monitor.stop()

        #expect(clock.sleeps.first == .milliseconds(400))
        #expect(try store.clipboardHistoryRegisters().map(\.text) == ["Loop capture"])
    }

    @Test func acceptsPlainTextIntoClipboardHistoryWithSourceAppAndFullSnapshot() async throws {
        let harness = try CaptureHarness()
        harness.clock.nowDate = CaptureTestSupport.baseTime
        harness.sourceApps.app = CaptureTestSupport.safari
        harness.pasteboard.provide(.plainText("Hello, Put"))

        let outcome = await harness.monitor.pollOnce()
        let registerID = try #require(outcome?.registerID)
        #expect(outcome == .captured(registerID))

        let registers = try harness.store.clipboardHistoryRegisters()
        #expect(registers.count == 1)
        let register = try #require(registers.first)
        #expect(register.id == registerID)
        #expect(register.putboardID == PutboardIdentifiers.clipboardHistory)
        #expect(register.kind == .text)
        #expect(register.text == "Hello, Put")
        #expect(register.sourceAppBundleID == "com.apple.Safari")
        #expect(register.sourceAppName == "Safari")
        #expect(register.capturedSnapshot == .plainText("Hello, Put"))
        #expect(register.snapshotPayload != nil)
        #expect(register.localPayload == nil)
        #expect(register.isSyncEligible)
        #expect(register.captureTime == CaptureTestSupport.baseTime)
        #expect(register.entryTime == CaptureTestSupport.baseTime)
        #expect(register.updatedAt == CaptureTestSupport.baseTime)
        #expect(harness.sourceApps.requests == 1)
        #expect(harness.notices.specs.isEmpty)

        let projection = try harness.store.projectionSnapshot()
        #expect(projection.registers.count == 1)
        #expect(projection.registers.first?.id == registerID)
        #expect(projection.registers.first?.text == "Hello, Put")
    }

    @Test func rejectsEmptyUnsupportedUnreadableAndUnstableSnapshots() async throws {
        let harness = try CaptureHarness()

        harness.pasteboard.provide(nil)
        #expect(await harness.monitor.pollOnce() == .skipped(.empty))

        harness.pasteboard.provide(
            PasteboardSnapshot(
                items: [
                    PasteboardItemSnapshot(
                        representations: [
                            PasteboardRepresentationSnapshot(
                                type: "com.example.unsupported-color",
                                data: Data([0x89, 0x50])
                            )
                        ]
                    )
                ]
            )
        )
        #expect(await harness.monitor.pollOnce() == .skipped(.unsupported))

        harness.pasteboard.readError = .unreadableRepresentation("public.png")
        harness.pasteboard.provide(.plainText("unreadable"))
        #expect(await harness.monitor.pollOnce() == .skipped(.unreadable))

        harness.pasteboard.readError = nil
        harness.pasteboard.onRead = { [weak pasteboard = harness.pasteboard] in
            pasteboard?.changeCount += 1
        }
        harness.pasteboard.provide(.plainText("racing"))
        #expect(await harness.monitor.pollOnce() == .skipped(.unstable))
        #expect(try harness.store.registers().isEmpty)
    }
}

extension CaptureOutcome {
    var registerID: UUID? {
        switch self {
        case .captured(let id), .coalesced(let id): id
        case .skipped: nil
        }
    }

    var isCaptured: Bool {
        if case .captured = self { return true }
        return false
    }
}
