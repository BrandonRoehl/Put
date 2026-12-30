import Foundation
import Testing

@testable import Put

struct CommitReorderTests {
    private let base = CaptureTestSupport.baseTime

    private func seed(_ store: SwiftDataPutStore, boardID: UUID, text: String, offset: Double)
        throws -> RegisterSnapshot
    {
        let time = base.addingTimeInterval(offset)
        let register = RegisterSnapshot(
            id: UUID(),
            putboardID: boardID,
            kind: .text,
            text: text,
            isSyncEligible: true,
            captureTime: time,
            entryTime: time,
            updatedAt: time
        )
        try store.saveRegister(register)
        return register
    }

    @Test func refreshEntryTimeMovesRegisterToFrontAndKeepsCaptureTime() throws {
        let store = try StorageFixtures.makeStore()
        try store.savePutboard(.clipboardHistory(updatedAt: base))
        let oldest = try seed(store, boardID: PutboardIdentifiers.clipboardHistory, text: "Oldest", offset: 0)
        _ = try seed(store, boardID: PutboardIdentifiers.clipboardHistory, text: "Middle", offset: 1)
        let newest = try seed(store, boardID: PutboardIdentifiers.clipboardHistory, text: "Newest", offset: 2)
        let commitTime = base.addingTimeInterval(100)

        let refreshed = try #require(
            try store.refreshEntryTime(id: oldest.id, at: commitTime)
        )

        #expect(refreshed.id == oldest.id)
        #expect(refreshed.putboardID == PutboardIdentifiers.clipboardHistory)
        #expect(refreshed.captureTime == oldest.captureTime)
        #expect(refreshed.entryTime == commitTime)
        #expect(refreshed.updatedAt == commitTime)
        #expect(try store.clipboardHistoryRegisters().map(\.text) == ["Oldest", "Newest", "Middle"])
        #expect(try store.register(id: newest.id)?.entryTime == newest.entryTime)
    }

    @Test func refreshEntryTimeWorksOnCustomPutboardAndOrdersAheadOfFutureEntries() throws {
        let store = try StorageFixtures.makeStore()
        let board = try store.createPutboard(name: "Work", color: .blue, at: base)
        let first = try seed(store, boardID: board.id, text: "First", offset: 0)
        let second = try seed(store, boardID: board.id, text: "Second", offset: 1)
        let future = try seed(store, boardID: board.id, text: "Future", offset: 500)

        let refreshed = try #require(
            try store.refreshEntryTime(id: first.id, at: base.addingTimeInterval(100))
        )

        #expect(refreshed.entryTime == future.entryTime!.addingTimeInterval(store.entryStep))
        #expect(refreshed.captureTime == first.captureTime)
        #expect(
            try store.registers(onPutboard: board.id).map(\.id) == [
                first.id, future.id, second.id,
            ]
        )
    }

    @Test func refreshEntryTimeMissingRegisterReturnsNil() throws {
        let store = try StorageFixtures.makeStore()
        #expect(try store.refreshEntryTime(id: UUID(), at: base) == nil)
    }

    @Test func commitMovesRegisterToFrontOfItsPutboard() throws {
        let store = try StorageFixtures.makeStore()
        try store.savePutboard(.clipboardHistory(updatedAt: base))
        let oldest = try seed(store, boardID: PutboardIdentifiers.clipboardHistory, text: "Oldest", offset: 0)
        _ = try seed(store, boardID: PutboardIdentifiers.clipboardHistory, text: "Middle", offset: 1)
        _ = try seed(store, boardID: PutboardIdentifiers.clipboardHistory, text: "Newest", offset: 2)

        let pasteboard = FakePasteboard()
        let executor = CommitExecutor(
            pasteboard: pasteboard,
            toastPresenter: FakeToastPresenter(),
            recordOwnWrite: { _ in }
        )
        let overlayStore = OverlayStore(store: store)
        let controller = OverlayController(
            store: overlayStore,
            menuController: AppMenuController(),
            commitExecutor: executor
        )

        controller.commit(oldest)

        #expect(pasteboard.writtenSnapshots == [.plainText("Oldest")])
        let registers = try store.clipboardHistoryRegisters()
        #expect(registers.map(\.text) == ["Oldest", "Newest", "Middle"])
        #expect(registers.first?.id == oldest.id)
        #expect(registers.first?.captureTime == oldest.captureTime)
        #expect(registers.first?.entryTime != oldest.entryTime)
    }

    @Test func failedCommitWriteLeavesOrderUnchanged() throws {
        let store = try StorageFixtures.makeStore()
        try store.savePutboard(.clipboardHistory(updatedAt: base))
        let oldest = try seed(store, boardID: PutboardIdentifiers.clipboardHistory, text: "Oldest", offset: 0)
        let newest = try seed(store, boardID: PutboardIdentifiers.clipboardHistory, text: "Newest", offset: 1)

        let pasteboard = FakePasteboard()
        pasteboard.writeError = .representationRejected(PasteboardTypeName.utf8PlainText)
        let executor = CommitExecutor(
            pasteboard: pasteboard,
            toastPresenter: FakeToastPresenter(),
            recordOwnWrite: { _ in }
        )
        let overlayStore = OverlayStore(store: store)
        let controller = OverlayController(
            store: overlayStore,
            menuController: AppMenuController(),
            commitExecutor: executor
        )

        controller.commit(oldest)

        #expect(try store.clipboardHistoryRegisters().map(\.id) == [newest.id, oldest.id])
        #expect(try store.register(id: oldest.id)?.entryTime == oldest.entryTime)
    }
}
