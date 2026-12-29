import Foundation
import Testing

@testable import Put

@MainActor
struct SwiftDataQueryScopeTests {
    private let base = StorageFixtures.timestamp

    private func saveText(
        _ text: String,
        id: UUID = UUID(),
        on boardID: UUID,
        entry: Date,
        in store: SwiftDataPutStore
    ) throws -> RegisterSnapshot {
        let register = RegisterSnapshot(
            id: id,
            putboardID: boardID,
            kind: .text,
            text: text,
            snapshotPayload: Data("payload-\(text)".utf8),
            isSyncEligible: true,
            captureTime: entry,
            entryTime: entry,
            updatedAt: entry
        )
        try store.saveRegister(register)
        return register
    }

    @Test func putboardScopedFetchIsolatesHistoryFromCustomPutboards() throws {
        let store = try StorageFixtures.makeStore()
        try store.savePutboard(.clipboardHistory(updatedAt: base))
        let custom = try store.createPutboard(name: "Work", color: .blue, at: base)
        let historyID = PutboardIdentifiers.clipboardHistory

        let historyOld = try saveText(
            "history old", on: historyID, entry: base, in: store
        )
        let historyNew = try saveText(
            "history new", on: historyID, entry: base.addingTimeInterval(10), in: store
        )
        let historyMiddle = try saveText(
            "history middle", on: historyID, entry: base.addingTimeInterval(5), in: store
        )
        let customNew = try saveText(
            "custom new", on: custom.id, entry: base.addingTimeInterval(20), in: store
        )
        let customOld = try saveText(
            "custom old", on: custom.id, entry: base.addingTimeInterval(15), in: store
        )

        let history = try store.registers(onPutboard: historyID)
        #expect(history.map(\.id) == [historyNew.id, historyMiddle.id, historyOld.id])
        #expect(history.allSatisfy { $0.putboardID == historyID })

        let customRegisters = try store.registers(onPutboard: custom.id)
        #expect(customRegisters.map(\.id) == [customNew.id, customOld.id])
        #expect(customRegisters.allSatisfy { $0.putboardID == custom.id })

        #expect(try store.registers().count == 5)

        let wrapped = ConfigurablePutStore(base: store)
        #expect(try wrapped.registers(onPutboard: custom.id).map(\.id) == [customNew.id, customOld.id])
    }

    @Test func evictionKeepsNewestEnteredOrderAndTieBreaksWithoutTouchingCustoms() throws {
        let store = try StorageFixtures.makeStore()
        try store.savePutboard(.clipboardHistory(updatedAt: base))
        let custom = try store.createPutboard(name: "Keep", color: .green, at: base)
        try store.setHistoryCapacity(100)
        let historyID = PutboardIdentifiers.clipboardHistory
        let idSmall = UUID(uuidString: "00000000-0000-0000-0000-000000000010")!
        let idBig = UUID(uuidString: "FFFFFFFF-0000-0000-0000-000000000010")!
        #expect(idSmall.uuidString < idBig.uuidString)

        for index in 0..<99 {
            _ = try saveText(
                "fresh \(index)",
                on: historyID,
                entry: base.addingTimeInterval(Double(index + 1)),
                in: store
            )
        }
        _ = try saveText("tie small", id: idSmall, on: historyID, entry: base, in: store)
        _ = try saveText("tie big", id: idBig, on: historyID, entry: base, in: store)
        let oldest = try saveText(
            "oldest",
            on: historyID,
            entry: base.addingTimeInterval(-1),
            in: store
        )
        for index in 0..<3 {
            _ = try saveText(
                "custom \(index)",
                on: custom.id,
                entry: base.addingTimeInterval(Double(index + 500)),
                in: store
            )
        }

        let evicted = try store.trimClipboardHistory(at: base.addingTimeInterval(200))
        #expect(Set(evicted) == Set([idBig, oldest.id]))

        let history = try store.clipboardHistoryRegisters()
        #expect(history.count == 100)
        #expect(history.first?.text == "fresh 98")
        #expect(history.last?.id == idSmall)
        #expect(!history.contains { $0.id == idBig || $0.id == oldest.id })
        #expect(try store.registers(onPutboard: custom.id).count == 3)
    }

    @Test func moveOrderingUsesOnlyDestinationLatestAndPreservesInputOrder() throws {
        let store = try StorageFixtures.makeStore()
        try store.savePutboard(.clipboardHistory(updatedAt: base))
        let custom = try store.createPutboard(name: "Custom", color: .orange, at: base)
        let historyID = PutboardIdentifiers.clipboardHistory

        _ = try saveText(
            "history future",
            on: historyID,
            entry: base.addingTimeInterval(1_000),
            in: store
        )
        let existing = try saveText(
            "existing",
            on: custom.id,
            entry: base.addingTimeInterval(10),
            in: store
        )
        let movingA = try saveText(
            "moving A",
            on: historyID,
            entry: base.addingTimeInterval(25),
            in: store
        )
        let movingB = try saveText(
            "moving B",
            on: historyID,
            entry: base.addingTimeInterval(30),
            in: store
        )
        let moveTime = base.addingTimeInterval(20)

        try store.moveRegisters(
            ids: [movingB.id, movingA.id],
            toPutboard: custom.id,
            at: moveTime
        )

        let destination = try store.registers(onPutboard: custom.id)
        #expect(destination.map(\.id) == [movingB.id, movingA.id, existing.id])
        #expect(destination[0].entryTime == moveTime)
        #expect(destination[1].entryTime == moveTime.addingTimeInterval(-store.entryStep))
        #expect(destination[0].captureTime == movingB.captureTime)
        #expect(destination[1].captureTime == movingA.captureTime)
        #expect(try store.registers(onPutboard: historyID).map(\.text) == ["history future"])
    }
}
