import Foundation
import Testing

@testable import Put

@MainActor
struct CaptureHistoryTests {
    private func saveSeed(
        _ text: String,
        at time: Date,
        in store: SwiftDataPutStore
    ) throws {
        try store.saveRegister(
            RegisterSnapshot(
                id: UUID(),
                putboardID: PutboardIdentifiers.clipboardHistory,
                kind: .text,
                text: text,
                isSyncEligible: true,
                captureTime: time,
                entryTime: time,
                updatedAt: time
            )
        )
    }

    @Test func capacityEvictsOldestEnteredAndDefaultsToOneThousand() async throws {
        let harness = try CaptureHarness()
        #expect(try harness.store.historyCapacity() == 1_000)
        try harness.store.setHistoryCapacity(100)

        let base = CaptureTestSupport.baseTime
        for index in 0..<99 {
            try saveSeed(
                "seed \(index)",
                at: base.addingTimeInterval(Double(index)),
                in: harness.store
            )
        }
        _ = await harness.copy("A", at: base.addingTimeInterval(100))
        _ = await harness.copy("B", at: base.addingTimeInterval(101))
        _ = await harness.copy("C", at: base.addingTimeInterval(102))
        var history = try harness.store.clipboardHistoryRegisters()
        #expect(history.count == 100)
        #expect(history.prefix(3).map(\.text) == ["C", "B", "A"])
        #expect(history.last?.text == "seed 2")

        _ = await harness.copy("B", at: base.addingTimeInterval(103))
        history = try harness.store.clipboardHistoryRegisters()
        #expect(history.count == 100)
        #expect(history.prefix(2).map(\.text) == ["B", "C"])
        #expect(history.last?.text == "seed 3")
        _ = await harness.copy("D", at: base.addingTimeInterval(104))
        history = try harness.store.clipboardHistoryRegisters()
        #expect(history.count == 100)
        #expect(history.prefix(2).map(\.text) == ["D", "B"])
        #expect(history.last?.text == "seed 4")
    }

    @Test func coalescingRefreshesEntryOrderBeforeCapacityEviction() async throws {
        let harness = try CaptureHarness()
        try harness.store.setHistoryCapacity(100)
        let base = CaptureTestSupport.baseTime
        _ = await harness.copy("A", at: base)
        _ = await harness.copy("B", at: base.addingTimeInterval(1))
        for index in 0..<98 {
            try saveSeed(
                "seed \(index)",
                at: base.addingTimeInterval(2 + Double(index) * 0.01),
                in: harness.store
            )
        }
        _ = await harness.copy("A", at: base.addingTimeInterval(100))
        var history = try harness.store.clipboardHistoryRegisters()
        #expect(history.count == 100)
        #expect(history.first?.text == "A")
        #expect(history.last?.text == "B")

        _ = await harness.copy("C", at: base.addingTimeInterval(101))
        history = try harness.store.clipboardHistoryRegisters()
        #expect(history.count == 100)
        #expect(history.prefix(2).map(\.text) == ["C", "A"])
        #expect(!history.contains { $0.text == "B" })
    }

    @Test func explicitTrimEvictsOldestEnteredRegisters() throws {
        let store = try StorageFixtures.makeStore()
        try store.savePutboard(.clipboardHistory(updatedAt: CaptureTestSupport.baseTime))
        try store.setHistoryCapacity(100)
        for index in 0..<103 {
            let time = CaptureTestSupport.baseTime.addingTimeInterval(Double(index))
            try saveSeed("item \(index)", at: time, in: store)
        }
        try store.trimClipboardHistory()
        #expect(
            try store.clipboardHistoryRegisters().map(\.text)
                == (3..<103).reversed().map { "item \($0)" }
        )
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
