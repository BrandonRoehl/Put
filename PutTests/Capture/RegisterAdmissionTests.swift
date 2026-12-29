import Foundation
import SwiftData
import Testing

@testable import Put

struct RegisterAdmissionTests {
    private let base = CaptureTestSupport.baseTime
    private let historyID = PutboardIdentifiers.clipboardHistory

    private func makeStoreWithHistory() throws -> SwiftDataPutStore {
        let store = try StorageFixtures.makeStore()
        try store.savePutboard(.clipboardHistory(updatedAt: base))
        return store
    }

    private func textRegister(
        id: UUID = UUID(),
        owner: UUID?,
        text: String,
        at date: Date
    ) -> RegisterSnapshot {
        RegisterSnapshot(
            id: id,
            putboardID: owner,
            kind: .text,
            text: text,
            isSyncEligible: true,
            captureTime: date,
            entryTime: date,
            updatedAt: date
        )
    }

    @Test func savingNewRegisterToClipboardHistoryPersistsIt() throws {
        let store = try makeStoreWithHistory()
        let register = textRegister(owner: historyID, text: "Hello", at: base)

        try store.saveRegister(register)

        #expect(try store.clipboardHistoryRegisters() == [register])
        #expect(try StorageFixtures.persistedRegisters(of: store) == [register])
    }

    @Test func customPutboardOwnerIsUnlimitedAndUntouchedByHistoryEviction() throws {
        let store = try makeStoreWithHistory()
        let custom = try store.createPutboard(name: "Keep", color: .blue, at: base)
        try store.setSetting("1", forKey: HistoryCapacity.settingKey)

        for index in 0..<3 {
            try store.saveRegister(
                textRegister(
                    owner: custom.id,
                    text: "custom \(index)",
                    at: base.addingTimeInterval(Double(index))
                )
            )
        }
        try store.saveRegister(
            textRegister(owner: historyID, text: "old history", at: base.addingTimeInterval(10))
        )
        try store.saveRegister(
            textRegister(owner: historyID, text: "new history", at: base.addingTimeInterval(11))
        )

        #expect(
            try store.registers(onPutboard: custom.id).map(\.text)
                == ["custom 2", "custom 1", "custom 0"]
        )
        #expect(try store.clipboardHistoryRegisters().map(\.text) == ["new history"])
        #expect(
            try store.registers(onPutboard: custom.id).count == 3
        )
    }

    @Test func nilOwnerNormalizesToExistingClipboardHistory() throws {
        let store = try makeStoreWithHistory()
        let register = textRegister(owner: nil, text: "No owner", at: base)

        try store.saveRegister(register)

        let saved = try #require(try store.register(id: register.id))
        #expect(saved.putboardID == historyID)
        #expect(try store.clipboardHistoryRegisters().map(\.id) == [register.id])
        #expect(try StorageFixtures.persistedRegisters(of: store).first?.putboardID == historyID)
    }

    @Test func nilOwnerWithoutClipboardHistoryFailsWithoutPersistingRegister() throws {
        let store = try StorageFixtures.makeStore()
        let historyMissing = textRegister(owner: nil, text: "No history", at: base)

        #expect(throws: PutStoreError.putboardNotFound(historyID)) {
            try store.saveRegister(historyMissing)
        }
        #expect(try store.registers().isEmpty)
        #expect(try StorageFixtures.persistedRegisters(of: store).isEmpty)

        let custom = try store.createPutboard(name: "Only custom", color: .green, at: base)
        let stillMissing = textRegister(owner: nil, text: "Still no history", at: base)
        #expect(throws: PutStoreError.putboardNotFound(historyID)) {
            try store.saveRegister(stillMissing)
        }
        #expect(try StorageFixtures.persistedRegisters(of: store).isEmpty)
        #expect(try StorageFixtures.persistedPutboards(of: store).map(\.id) == [custom.id])

        let explicitCustom = textRegister(owner: custom.id, text: "Explicit owner", at: base)
        try store.saveRegister(explicitCustom)
        #expect(try store.register(id: explicitCustom.id)?.putboardID == custom.id)
    }

    @Test func newRegisterWithUnknownOwnerFailsLeavingPersistedStateUnchanged() throws {
        let store = try StorageFixtures.makeStore()
        try StorageFixtures.seed(store)
        let registersBefore = try StorageFixtures.persistedRegisters(of: store)
        let boardsBefore = try StorageFixtures.persistedPutboards(of: store)
        let unknownOwner = UUID()
        let register = textRegister(
            owner: unknownOwner,
            text: "Unknown owner",
            at: base.addingTimeInterval(100)
        )

        #expect(throws: PutStoreError.putboardNotFound(unknownOwner)) {
            try store.saveRegister(register)
        }

        #expect(try StorageFixtures.persistedRegisters(of: store) == registersBefore)
        #expect(try StorageFixtures.persistedPutboards(of: store) == boardsBefore)
        #expect(try store.register(id: register.id) == nil)
    }

    @Test func updatingRegisterToUnknownOwnerPreservesPreviouslyPersistedState() throws {
        let store = try StorageFixtures.makeStore()
        try StorageFixtures.seed(store)
        let original = try #require(
            try store.register(id: StorageFixtures.historyRegisterID)
        )
        let unknownOwner = UUID()
        var updated = original
        updated.putboardID = unknownOwner
        updated.text = "changed"
        updated.captureTime = base.addingTimeInterval(10)
        updated.entryTime = base.addingTimeInterval(11)
        updated.updatedAt = base.addingTimeInterval(12)
        let registersBefore = try StorageFixtures.persistedRegisters(of: store)

        #expect(throws: PutStoreError.putboardNotFound(unknownOwner)) {
            try store.saveRegister(updated)
        }

        #expect(try store.register(id: original.id) == original)
        #expect(try StorageFixtures.persistedRegisters(of: store) == registersBefore)
    }

    @Test func canonicalAdmissionEvictsHistoryOverflowWithoutSeparateTrim() throws {
        let store = try makeStoreWithHistory()
        let custom = try store.createPutboard(name: "Keep", color: .blue, at: base)
        try store.setSetting("2", forKey: HistoryCapacity.settingKey)
        let old = textRegister(owner: historyID, text: "old", at: base)
        let middle = textRegister(
            owner: historyID,
            text: "middle",
            at: base.addingTimeInterval(1)
        )
        let newest = textRegister(
            owner: historyID,
            text: "newest",
            at: base.addingTimeInterval(2)
        )
        let customRegister = textRegister(owner: custom.id, text: "custom", at: base)

        try store.saveRegister(old)
        try store.saveRegister(middle)
        try store.saveRegister(newest)
        try store.saveRegister(customRegister)

        let expected = [newest, middle, customRegister].sorted {
            StorageSnapshotSorting.registers($0, $1)
        }
        #expect(try StorageFixtures.persistedRegisters(of: store) == expected)
        #expect(try store.clipboardHistoryRegisters().map(\.id) == [newest.id, middle.id])
        #expect(try store.register(id: old.id) == nil)
        #expect(try store.registers(onPutboard: custom.id).map(\.id) == [customRegister.id])
    }
}
