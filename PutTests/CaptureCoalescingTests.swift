import Foundation
import Testing

@testable import Put

@MainActor
struct CaptureCoalescingTests {
    @Test func selfWriteSuppressionUsesExactChangeCountWithoutTimeWindow() async throws {
        let harness = try CaptureHarness()
        let ownChangeCount = try harness.pasteboard.write(.plainText("Put wrote this"))
        harness.monitor.recordOwnWrite(changeCount: ownChangeCount)

        harness.clock.nowDate = CaptureTestSupport.baseTime.addingTimeInterval(600)
        #expect(await harness.monitor.pollOnce() == .skipped(.ownWrite))
        #expect(try harness.store.registers().isEmpty)

        harness.sourceApps.app = CaptureTestSupport.notes
        harness.pasteboard.provide(.plainText("External copy"))
        let outcome = await harness.monitor.pollOnce()
        #expect(try #require(outcome).isCaptured)
        #expect(try harness.store.clipboardHistoryRegisters().first?.text == "External copy")
    }

    @Test func staleRecordedOwnWriteCountDoesNotSuppressOtherChangeCounts() async throws {
        let harness = try CaptureHarness()
        harness.monitor.recordOwnWrite(changeCount: 99)
        harness.pasteboard.provide(.plainText("external"))
        #expect(try #require(await harness.monitor.pollOnce()).isCaptured)

        let ownCount = try harness.pasteboard.write(.plainText("own"))
        harness.monitor.recordOwnWrite(changeCount: ownCount)
        #expect(await harness.monitor.pollOnce() == .skipped(.ownWrite))
    }

    @Test func consecutiveExactDuplicatesCoalesceAndRefreshTimesAndSourceApp() async throws {
        let harness = try CaptureHarness()
        let firstTime = CaptureTestSupport.baseTime
        let first = await harness.copy("A", at: firstTime, app: CaptureTestSupport.safari)
        let registerID = try #require(first?.registerID)

        let secondTime = firstTime.addingTimeInterval(30)
        let second = await harness.copy("A", at: secondTime, app: CaptureTestSupport.notes)
        #expect(second == .coalesced(registerID))

        let registers = try harness.store.clipboardHistoryRegisters()
        #expect(registers.count == 1)
        let register = try #require(registers.first)
        #expect(register.id == registerID)
        #expect(register.captureTime == secondTime)
        #expect(register.entryTime == secondTime)
        #expect(register.updatedAt == secondTime)
        #expect(register.sourceAppBundleID == "com.apple.Notes")
        #expect(register.sourceAppName == "Notes")
    }

    @Test func nonconsecutiveDuplicatesCreateNewRegistersOrderedNewestEnteredFirst() async throws {
        let harness = try CaptureHarness()
        let base = CaptureTestSupport.baseTime
        let a1 = await harness.copy("A", at: base)
        _ = await harness.copy("B", at: base.addingTimeInterval(1))
        let a2 = await harness.copy("A", at: base.addingTimeInterval(2))
        _ = await harness.copy("B", at: base.addingTimeInterval(3))

        let registers = try harness.store.clipboardHistoryRegisters()
        #expect(registers.count == 4)
        #expect(registers.map(\.text) == ["B", "A", "B", "A"])
        #expect(
            registers.map(\.entryTime) == [
                base.addingTimeInterval(3),
                base.addingTimeInterval(2),
                base.addingTimeInterval(1),
                base,
            ])
        #expect(a1?.registerID != a2?.registerID)
        #expect(try harness.store.registers().map(\.text) == ["B", "A", "B", "A"])
    }

    @Test func snapshotEqualityRequiresExactRepresentationsForCoalescing() async throws {
        let harness = try CaptureHarness()
        let base = CaptureTestSupport.baseTime
        harness.pasteboard.provide(.plainText("same"))
        let first = await harness.monitor.pollOnce()
        #expect(try #require(first).isCaptured)

        harness.clock.nowDate = base.addingTimeInterval(5)
        harness.pasteboard.provide(
            CaptureTestSupport.snapshot(
                text: "same",
                extraRepresentations: [
                    PasteboardRepresentationSnapshot(type: "public.rtf", data: Data("rtf".utf8))
                ]
            )
        )
        let second = await harness.monitor.pollOnce()
        #expect(try #require(second).isCaptured)
        #expect(try harness.store.registers().count == 2)
    }
}
