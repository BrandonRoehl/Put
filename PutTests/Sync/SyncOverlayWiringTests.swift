import Foundation
import Testing
@testable import Put

struct SyncOverlayWiringTests {
    @Test func overlayPutboardAndRegisterActionsRefreshProjectionWhileEnabled() async throws {
        let store = try StorageFixtures.makeStore()
        try StorageFixtures.seed(store)
        let factory = SyncTestTransportFactory()
        let (model, _) = SyncTestFixtures.makeModel(store: store, factory: factory)
        await model.setEnabled(true)
        let transport = try #require(factory.transports.first)
        let overlay = OverlayStore(
            store: store,
            loader: SwiftDataRegisterLoader(container: store.container)
        )
        overlay.onStoreMutated = { model.requestRefresh() }
        await overlay.presentForTesting()
        let base = StorageFixtures.timestamp.addingTimeInterval(100)

        let board = try #require(
            overlay.addPutboard(at: base)
        )
        await model.waitForRefresh()
        #expect(transport.remoteSnapshot.putboards.contains { $0.id == board.id })
        overlay.commitRename(of: board.id, to: "Wired", at: base.addingTimeInterval(1))
        await model.waitForRefresh()
        #expect(
            transport.remoteSnapshot.putboards.first { $0.id == board.id }?.name == "Wired"
        )
        try overlay.recolorPutboard(
            id: board.id,
            color: .blue,
            at: base.addingTimeInterval(2)
        )
        await model.waitForRefresh()
        #expect(
            transport.remoteSnapshot.putboards.first { $0.id == board.id }?.colorName
                == PutboardPalette.blue.rawValue
        )

        let second = try #require(
            overlay.addPutboard(at: base.addingTimeInterval(3))
        )
        await model.waitForRefresh()
        try overlay.movePutboardTab(
            id: second.id,
            to: board.id,
            at: base.addingTimeInterval(4)
        )
        await model.waitForRefresh()
        let projectedOrder = transport.remoteSnapshot.putboards
            .filter(\.isCustom)
            .map(\.id)
        #expect(projectedOrder == [StorageFixtures.customBoardID, second.id, board.id])

        try overlay.moveRegister(
            id: StorageFixtures.customRegisterID,
            to: board.id,
            at: base.addingTimeInterval(5)
        )
        await model.waitForRefresh()
        #expect(
            transport.remoteSnapshot.registers.first { $0.id == StorageFixtures.customRegisterID }?
                .putboardID == board.id
        )
        try overlay.deleteRegister(id: StorageFixtures.customRegisterID)
        await model.waitForRefresh()
        #expect(
            !transport.remoteSnapshot.registers.contains {
                $0.id == StorageFixtures.customRegisterID
            }
        )
        try overlay.deletePutboard(id: board.id, at: base.addingTimeInterval(6))
        await model.waitForRefresh()
        #expect(!transport.remoteSnapshot.putboards.contains { $0.id == board.id })
        #expect(try store.putboard(id: StorageFixtures.customBoardID) != nil)
    }
}
