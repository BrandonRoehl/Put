import Foundation
import Testing

@testable import Put

struct OverlayStoreTests {
    private func makeStoreWithRegisters() throws -> SwiftDataPutStore {
        let store = try StorageFixtures.makeStore()
        try store.saveRegisterBin(.clipboardHistory(updatedAt: CaptureTestSupport.baseTime))
        for (index, text) in ["Oldest", "Middle", "Newest"].enumerated() {
            let time = CaptureTestSupport.baseTime.addingTimeInterval(Double(index))
            try store.saveRegister(
                RegisterSnapshot(
                    id: UUID(),
                    registerBinID: RegisterBinIdentifiers.clipboardHistory,
                    kind: .text,
                    text: text,
                    isSyncEligible: true,
                    captureTime: time,
                    entryTime: time,
                    updatedAt: time
                )
            )
        }
        return store
    }

    @Test func presentSelectsFirstNewestEnteredAndDismissClearsSelection() async throws {
        let store = try makeStoreWithRegisters()
        var committed: [String] = []
        let overlayStore = OverlayStore(
            store: store,
            loader: SwiftDataRegisterLoader(container: store.container)
        ) { committed.append($0.text ?? "") }

        await overlayStore.presentForTesting()
        #expect(overlayStore.isPresented)
        #expect(overlayStore.registers.map(\.text) == ["Newest", "Middle", "Oldest"])
        #expect(overlayStore.selectedRegister?.text == "Newest")

        overlayStore.selectNext()
        #expect(overlayStore.selectedRegister?.text == "Middle")
        overlayStore.selectNext()
        #expect(overlayStore.selectedRegister?.text == "Oldest")
        overlayStore.selectNext()
        #expect(overlayStore.selectedRegister?.text == "Oldest")
        overlayStore.selectPrevious()
        #expect(overlayStore.selectedRegister?.text == "Middle")
        overlayStore.selectPrevious()
        overlayStore.selectPrevious()
        #expect(overlayStore.selectedRegister?.text == "Newest")

        overlayStore.commitSelected()
        await overlayStore.waitForPendingRegisterAction()
        #expect(committed == ["Newest"])

        let oldestID = try #require(overlayStore.registers.last?.id)
        overlayStore.commit(registerID: oldestID)
        await overlayStore.waitForPendingRegisterAction()
        #expect(committed == ["Newest", "Oldest"])

        overlayStore.markDismissed()
        #expect(!overlayStore.isPresented)
        #expect(overlayStore.selectedRegisterID == nil)
        #expect(overlayStore.selectedRegister == nil)

        overlayStore.commitSelected()
        await overlayStore.waitForPendingRegisterAction()
        #expect(committed.count == 2)

        await overlayStore.presentForTesting()
        #expect(overlayStore.selectedRegister?.text == "Newest")
    }

    @Test func reloadPreservesSelectionWhileRegisterExistsAndFallsBackWhenDeleted() async throws {
        let store = try makeStoreWithRegisters()
        let overlayStore = OverlayStore(
            store: store,
            loader: SwiftDataRegisterLoader(container: store.container)
        )
        await overlayStore.presentForTesting()
        let middleID = overlayStore.registers[1].id
        overlayStore.selectNext()
        #expect(overlayStore.selectedRegisterID == middleID)

        let newerTime = CaptureTestSupport.baseTime.addingTimeInterval(60)
        let newID = UUID()
        try store.saveRegister(
            RegisterSnapshot(
                id: newID,
                registerBinID: RegisterBinIdentifiers.clipboardHistory,
                kind: .text,
                text: "Live capture",
                isSyncEligible: true,
                captureTime: newerTime,
                entryTime: newerTime,
                updatedAt: newerTime
            )
        )
        await overlayStore.reloadRegistersForTesting()
        #expect(overlayStore.registers.first?.id == newID)
        #expect(overlayStore.selectedRegisterID == middleID)

        try store.deleteRegister(id: middleID)
        await overlayStore.reloadRegistersForTesting()
        #expect(overlayStore.selectedRegisterID == newID)
    }

    @Test func emptyHistoryPresentsEmptyStateWithoutSelection() async throws {
        let store = try StorageFixtures.makeStore()
        let overlayStore = OverlayStore(
            store: store,
            loader: SwiftDataRegisterLoader(container: store.container)
        )
        await overlayStore.presentForTesting()
        #expect(overlayStore.isPresented)
        #expect(overlayStore.registers.isEmpty)
        #expect(overlayStore.selectedRegisterID == nil)
        overlayStore.selectNext()
        #expect(overlayStore.selectedRegisterID == nil)
        var committed = false
        overlayStore.onCommit = { _ in committed = true }
        overlayStore.commitSelected()
        await overlayStore.waitForPendingRegisterAction()
        #expect(!committed)
    }
}
