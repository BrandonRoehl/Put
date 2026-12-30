import Foundation
import SwiftData
import Testing

@testable import Put

private enum InjectedSaveError: Error, Equatable {
    case failed
}

struct RegisterAdmissionRollbackTests {
    private let base = CaptureTestSupport.baseTime
    private let historyID = RegisterBinIdentifiers.clipboardHistory

    private func textRegister(
        id: UUID = UUID(),
        owner: UUID?,
        text: String,
        at date: Date
    ) -> RegisterSnapshot {
        RegisterSnapshot(
            id: id,
            registerBinID: owner,
            kind: .text,
            text: text,
            isSyncEligible: true,
            captureTime: date,
            entryTime: date,
            updatedAt: date
        )
    }

    @Test func failedNewAdmissionRollsBackInsertAndEviction() throws {
        let store = try StorageFixtures.makeStore()
        try store.saveRegisterBin(.clipboardHistory(updatedAt: base))
        let custom = try store.createRegisterBin(name: "Keep", color: .blue, at: base)
        try store.setSetting("2", forKey: HistoryCapacity.settingKey)
        let old = textRegister(owner: historyID, text: "old", at: base)
        let newer = textRegister(
            owner: historyID,
            text: "newer",
            at: base.addingTimeInterval(1)
        )
        let customRegister = textRegister(owner: custom.id, text: "custom", at: base)
        try store.saveRegister(old)
        try store.saveRegister(newer)
        try store.saveRegister(customRegister)
        let before = try StorageFixtures.persistedRegisters(of: store)
        let boardsBefore = try StorageFixtures.persistedRegisterBins(of: store)
        let incoming = textRegister(
            owner: historyID,
            text: "incoming",
            at: base.addingTimeInterval(2)
        )
        store.injectedSaveFailure = InjectedSaveError.failed

        #expect(throws: InjectedSaveError.failed) {
            try store.saveRegister(incoming)
        }

        #expect(store.injectedSaveFailure == nil)
        #expect(try StorageFixtures.persistedRegisters(of: store) == before)
        #expect(try StorageFixtures.persistedRegisterBins(of: store) == boardsBefore)
        #expect(try store.register(id: incoming.id) == nil)
        #expect(try store.register(id: old.id) == old)
        #expect(try store.clipboardHistoryRegisters().map(\.id) == [newer.id, old.id])
    }

    @Test func failedCoalescingUpdateAndEvictionRollsBackEverything() throws {
        let store = try StorageFixtures.makeStore()
        try store.saveRegisterBin(.clipboardHistory(updatedAt: base))
        let first = textRegister(owner: historyID, text: "first", at: base)
        let second = textRegister(
            owner: historyID,
            text: "second",
            at: base.addingTimeInterval(1)
        )
        let third = textRegister(
            owner: historyID,
            text: "third",
            at: base.addingTimeInterval(2)
        )
        try store.saveRegister(first)
        try store.saveRegister(second)
        try store.saveRegister(third)
        try store.setSetting("2", forKey: HistoryCapacity.settingKey)
        let before = try StorageFixtures.persistedRegisters(of: store)

        var refreshed = third
        refreshed.captureTime = base.addingTimeInterval(30)
        refreshed.entryTime = base.addingTimeInterval(30)
        refreshed.updatedAt = base.addingTimeInterval(30)
        refreshed.sourceAppBundleID = "com.apple.Notes"
        refreshed.sourceAppName = "Notes"
        store.injectedSaveFailure = InjectedSaveError.failed

        #expect(throws: InjectedSaveError.failed) {
            try store.saveRegister(refreshed)
        }

        #expect(try StorageFixtures.persistedRegisters(of: store) == before)
        #expect(try store.register(id: third.id) == third)
        #expect(try store.register(id: first.id) == first)
        #expect(try store.clipboardHistoryRegisters().map(\.id) == [third.id, second.id, first.id])
    }

    @Test func failedLocalAdmissionNeverEmitsSuccessOutcomeOrRefreshesState() async throws {
        let harness = try CaptureHarness()
        var outcomes: [CaptureOutcome] = []
        harness.monitor.onOutcome = { outcomes.append($0) }
        let first = await harness.copy("A", at: base, app: CaptureTestSupport.safari)
        let firstID = try #require(first?.registerID)
        #expect(outcomes == [.captured(firstID)])
        let before = try StorageFixtures.persistedRegisters(of: harness.store)

        harness.store.injectedSaveFailure = InjectedSaveError.failed
        let failedCapture = await harness.copy(
            "B",
            at: base.addingTimeInterval(1),
            app: CaptureTestSupport.notes
        )
        #expect(failedCapture == .skipped(.storageFailed))
        #expect(outcomes == [.captured(firstID)])
        #expect(try StorageFixtures.persistedRegisters(of: harness.store) == before)
        #expect(harness.notices.specs.isEmpty)

        harness.store.injectedSaveFailure = InjectedSaveError.failed
        let failedCoalesce = await harness.copy(
            "A",
            at: base.addingTimeInterval(30),
            app: CaptureTestSupport.notes
        )
        #expect(failedCoalesce == .skipped(.storageFailed))
        #expect(outcomes == [.captured(firstID)])
        #expect(try StorageFixtures.persistedRegisters(of: harness.store) == before)
        #expect(try harness.store.register(id: firstID) == before.first)
        #expect(harness.notices.specs.isEmpty)
    }
}
