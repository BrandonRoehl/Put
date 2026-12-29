import Foundation
import Testing

@testable import Put

@MainActor
struct CaptureHistoryTests {
    @Test func capacityEvictsOldestEnteredAndDefaultsToOneThousand() async throws {
        let harness = try CaptureHarness()
        #expect(try harness.store.historyCapacity() == 1_000)
        try harness.store.setSetting("2", forKey: HistoryCapacity.settingKey)

        let base = CaptureTestSupport.baseTime
        _ = await harness.copy("A", at: base)
        _ = await harness.copy("B", at: base.addingTimeInterval(1))
        _ = await harness.copy("C", at: base.addingTimeInterval(2))
        #expect(try harness.store.clipboardHistoryRegisters().map(\.text) == ["C", "B"])

        _ = await harness.copy("B", at: base.addingTimeInterval(3))
        #expect(try harness.store.clipboardHistoryRegisters().map(\.text) == ["B", "C"])
        _ = await harness.copy("D", at: base.addingTimeInterval(4))
        #expect(try harness.store.clipboardHistoryRegisters().map(\.text) == ["D", "B"])
    }

    @Test func coalescingRefreshesEntryOrderBeforeCapacityEviction() async throws {
        let harness = try CaptureHarness()
        try harness.store.setSetting("2", forKey: HistoryCapacity.settingKey)
        let base = CaptureTestSupport.baseTime
        _ = await harness.copy("A", at: base)
        _ = await harness.copy("B", at: base.addingTimeInterval(1))
        _ = await harness.copy("A", at: base.addingTimeInterval(2))
        #expect(try harness.store.clipboardHistoryRegisters().map(\.text) == ["A", "B"])

        _ = await harness.copy("C", at: base.addingTimeInterval(3))
        #expect(try harness.store.clipboardHistoryRegisters().map(\.text) == ["C", "A"])
    }

    @Test func explicitTrimEvictsOldestEnteredRegisters() throws {
        let store = try StorageFixtures.makeStore()
        try store.savePutboard(.clipboardHistory(updatedAt: CaptureTestSupport.baseTime))
        try store.setSetting("1", forKey: HistoryCapacity.settingKey)
        for index in 0..<3 {
            let time = CaptureTestSupport.baseTime.addingTimeInterval(Double(index))
            try store.saveRegister(
                RegisterSnapshot(
                    id: UUID(),
                    putboardID: PutboardIdentifiers.clipboardHistory,
                    kind: .text,
                    text: "item \(index)",
                    isSyncEligible: true,
                    captureTime: time,
                    entryTime: time,
                    updatedAt: time
                )
            )
        }
        try store.trimClipboardHistory()
        #expect(try store.clipboardHistoryRegisters().map(\.text) == ["item 2"])
    }

    @Test func persistedByteCapSkipsWithoutPartialPersistAndShowsNotice() async throws {
        #expect(RegisterByteAccounting.maxPersistedBytes == 100_000_000)
        #expect(
            RegisterByteAccounting.persistedBytes(
                snapshotPayloadBytes: 100_000_000,
                localPayloadBytes: 0,
                textBytes: 0
            ) == 100_000_000
        )

        let harness = try CaptureHarness(byteCap: 256)
        let accepted = await harness.copy("ok", at: CaptureTestSupport.baseTime)
        #expect(try #require(accepted).isCaptured)
        #expect(try harness.store.registers().count == 1)

        let huge = String(repeating: "a", count: 1_000)
        let rejected = await harness.copy(
            huge,
            at: CaptureTestSupport.baseTime.addingTimeInterval(1)
        )
        #expect(rejected == .skipped(.tooLarge))
        #expect(try harness.store.registers().count == 1)
        #expect(try harness.store.clipboardHistoryRegisters().first?.text == "ok")
        #expect(harness.notices.specs.count == 1)
        let notice = try #require(harness.notices.specs.first)
        #expect(notice.message == "Register is too large to save")
        #expect(notice.keycap == nil)
        #expect(notice.fadeIn == 0.15)
        #expect(notice.hold == 2.0)
        #expect(notice.fadeOut == 0.3)
    }
}
