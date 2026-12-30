import Foundation
import Testing

@testable import Put

struct CommitReorderTests {
    private enum SaveError: Error { case failed }

    private let base = CaptureTestSupport.baseTime

    private func seed(_ store: SwiftDataPutStore, boardID: UUID, text: String, offset: Double)
        throws -> RegisterSnapshot
    {
        let time = base.addingTimeInterval(offset)
        let register = RegisterSnapshot(
            id: UUID(),
            registerBinID: boardID,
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
        try store.saveRegisterBin(.clipboardHistory(updatedAt: base))
        let oldest = try seed(store, boardID: RegisterBinIdentifiers.clipboardHistory, text: "Oldest", offset: 0)
        _ = try seed(store, boardID: RegisterBinIdentifiers.clipboardHistory, text: "Middle", offset: 1)
        let newest = try seed(store, boardID: RegisterBinIdentifiers.clipboardHistory, text: "Newest", offset: 2)
        let commitTime = base.addingTimeInterval(100)

        let refreshed = try #require(
            try store.refreshEntryTime(id: oldest.id, at: commitTime)
        )

        #expect(refreshed.id == oldest.id)
        #expect(refreshed.registerBinID == RegisterBinIdentifiers.clipboardHistory)
        #expect(refreshed.captureTime == oldest.captureTime)
        #expect(refreshed.entryTime == commitTime)
        #expect(refreshed.updatedAt == commitTime)
        #expect(try store.clipboardHistoryRegisters().map(\.text) == ["Oldest", "Newest", "Middle"])
        #expect(try store.register(id: newest.id)?.entryTime == newest.entryTime)
    }

    @Test func refreshEntryTimeWorksOnCustomRegisterBinAndOrdersAheadOfFutureEntries() throws {
        let store = try StorageFixtures.makeStore()
        let board = try store.createRegisterBin(name: "Work", color: .blue, at: base)
        let first = try seed(store, boardID: board.id, text: "First", offset: 0)
        let second = try seed(store, boardID: board.id, text: "Second", offset: 1)
        let future = try seed(store, boardID: board.id, text: "Future", offset: 500)

        let refreshed = try #require(
            try store.refreshEntryTime(id: first.id, at: base.addingTimeInterval(100))
        )

        #expect(refreshed.entryTime == future.entryTime!.addingTimeInterval(store.entryStep))
        #expect(refreshed.captureTime == first.captureTime)
        #expect(
            try store.registers(onRegisterBin: board.id).map(\.id) == [
                first.id, future.id, second.id,
            ]
        )
    }

    @Test func refreshEntryTimeMissingRegisterReturnsNil() throws {
        let store = try StorageFixtures.makeStore()
        #expect(try store.refreshEntryTime(id: UUID(), at: base) == nil)
    }

    @Test func refreshEntryTimeAdvancesUpdatedAtPastClockSkewedPreviousValue() throws {
        let store = try StorageFixtures.makeStore()
        try store.saveRegisterBin(.clipboardHistory(updatedAt: base))
        let future = base.addingTimeInterval(500)
        let register = RegisterSnapshot(
            id: UUID(),
            registerBinID: RegisterBinIdentifiers.clipboardHistory,
            kind: .text,
            text: "Skewed",
            isSyncEligible: true,
            captureTime: base,
            entryTime: base,
            updatedAt: future
        )
        try store.saveRegister(register)

        let refreshed = try #require(
            try store.refreshEntryTime(id: register.id, at: base.addingTimeInterval(100))
        )

        #expect(refreshed.updatedAt == future.addingTimeInterval(store.entryStep))
        #expect(refreshed.captureTime == register.captureTime)
    }

    @Test func moveRegistersAdvancesUpdatedAtPastClockSkewedPreviousValue() throws {
        let store = try StorageFixtures.makeStore()
        try store.saveRegisterBin(.clipboardHistory(updatedAt: base))
        let board = try store.createRegisterBin(name: "Work", color: .blue, at: base)
        let future = base.addingTimeInterval(500)
        let register = RegisterSnapshot(
            id: UUID(),
            registerBinID: RegisterBinIdentifiers.clipboardHistory,
            kind: .text,
            text: "Skewed",
            isSyncEligible: true,
            captureTime: base,
            entryTime: base,
            updatedAt: future
        )
        try store.saveRegister(register)

        let moved = try #require(
            try store.moveRegister(id: register.id, toRegisterBin: board.id, at: base.addingTimeInterval(100))
        )

        #expect(moved.updatedAt == future.addingTimeInterval(store.entryStep))
    }

    @Test func directPasteCommitRefreshesEntryTimeAndOrder() async throws {
        let store = try StorageFixtures.makeStore()
        try store.saveRegisterBin(.clipboardHistory(updatedAt: base))
        let oldest = try seed(
            store, boardID: RegisterBinIdentifiers.clipboardHistory, text: "Oldest", offset: 0)
        _ = try seed(store, boardID: RegisterBinIdentifiers.clipboardHistory, text: "Newest", offset: 1)
        let harness = try DirectPasteHarness(store: store)
        harness.accessibility.trusted = true
        harness.previousApp.frontmost = true
        let commitTime = base.addingTimeInterval(100)
        let overlay = OverlayStore(store: store, loader: SwiftDataRegisterLoader(container: store.container))

        let task = harness.coordinator.commit(
            oldest,
            plainTextOnly: false,
            fileReferences: nil,
            previousApp: PreviousAppTarget(harness.previousApp),
            beforeCompletion: {
                overlay.recordCommit(registerID: oldest.id, at: commitTime)
            }
        )
        await task.value

        #expect(harness.poster.postCount == 1)
        let registers = try store.clipboardHistoryRegisters()
        #expect(registers.map(\.text) == ["Oldest", "Newest"])
        #expect(registers.first?.id == oldest.id)
        #expect(registers.first?.captureTime == oldest.captureTime)
        #expect(registers.first?.entryTime == commitTime)
        #expect(registers.first?.updatedAt == commitTime)
    }

    @Test func quickPasteCommitRefreshesEntryTimeAndOrder() async throws {
        let store = try StorageFixtures.makeStore()
        try store.saveRegisterBin(.clipboardHistory(updatedAt: base))
        let oldest = try seed(
            store, boardID: RegisterBinIdentifiers.clipboardHistory, text: "Oldest", offset: 0)
        _ = try seed(store, boardID: RegisterBinIdentifiers.clipboardHistory, text: "Newest", offset: 1)

        let pasteboard = FakePasteboard()
        let executor = CommitExecutor(
            pasteboard: pasteboard,
            toastPresenter: FakeToastPresenter(),
            recordOwnWrite: { _ in }
        )
        let overlay = OverlayStore(store: store, loader: SwiftDataRegisterLoader(container: store.container))
        let controller = OverlayController(
            store: overlay,
            menuController: AppMenuController(),
            commitExecutor: executor
        )
        overlay.onCommit = { controller.commit($0) }
        await overlay.presentForTesting()

        controller.handleQuickPaste(slot: 2)
        await overlay.waitForPendingRegisterAction()
        await controller.waitForPendingCommit()

        #expect(pasteboard.writtenSnapshots == [.plainText("Oldest")])
        let registers = try store.clipboardHistoryRegisters()
        #expect(registers.map(\.text) == ["Oldest", "Newest"])
        #expect(registers.first?.id == oldest.id)
        #expect(registers.first?.captureTime == oldest.captureTime)
        #expect(registers.first?.entryTime != oldest.entryTime)
    }

    @Test func lazyCommitRefreshesEntryTimeAndOrder() async throws {
        let store = try StorageFixtures.makeStore()
        try store.saveRegisterBin(.clipboardHistory(updatedAt: base))
        let oldest = try seed(
            store, boardID: RegisterBinIdentifiers.clipboardHistory, text: "Oldest", offset: 0)
        _ = try seed(store, boardID: RegisterBinIdentifiers.clipboardHistory, text: "Newest", offset: 1)

        let pasteboard = FakePasteboard()
        let executor = CommitExecutor(
            pasteboard: pasteboard,
            toastPresenter: FakeToastPresenter(),
            recordOwnWrite: { _ in }
        )
        let loader = SwiftDataRegisterLoader(container: store.container)
        let overlay = OverlayStore(store: store, loader: loader)
        let controller = OverlayController(
            store: overlay,
            menuController: AppMenuController(),
            commitExecutor: executor
        )
        overlay.onCommit = { controller.commit($0) }
        overlay.markPresented()
        await overlay.waitForPendingSummaryLoad()
        overlay.selectNext()

        let committed = await overlay.commitSelectedLazily()
        await controller.waitForPendingCommit()

        #expect(committed?.id == oldest.id)
        #expect(pasteboard.writtenSnapshots == [.plainText("Oldest")])
        let registers = try store.clipboardHistoryRegisters()
        #expect(registers.map(\.text) == ["Oldest", "Newest"])
        #expect(registers.first?.id == oldest.id)
        #expect(registers.first?.captureTime == oldest.captureTime)
        #expect(registers.first?.entryTime != oldest.entryTime)
    }

    @Test func syncRoundTripCarriesRefreshedEntryTimeAndOrder() async throws {
        let storeA = try StorageFixtures.makeStore()
        let storeB = try StorageFixtures.makeStore()
        let oldestID = UUID()
        let newestID = UUID()
        let seeded: [(UUID, String, Double)] = [
            (oldestID, "Oldest", 0), (newestID, "Newest", 1),
        ]
        for store in [storeA, storeB] {
            try store.saveRegisterBin(.clipboardHistory(updatedAt: base))
            for (id, text, offset) in seeded {
                let time = base.addingTimeInterval(offset)
                try store.saveRegister(
                    RegisterSnapshot(
                        id: id,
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
        }
        let transport = SyncTestTransport()
        let controllerA = SyncProjectionController(store: storeA) { transport }
        let controllerB = SyncProjectionController(store: storeB) { transport }
        try await controllerA.setEnabled(true)
        try await controllerB.setEnabled(true)

        let commitTime = base.addingTimeInterval(100)
        _ = try storeA.refreshEntryTime(id: oldestID, at: commitTime)
        try await controllerA.refreshFromStore()
        try await controllerB.refreshFromStore()

        let registers = try storeB.clipboardHistoryRegisters()
        #expect(registers.map(\.text) == ["Oldest", "Newest"])
        #expect(registers.first?.id == oldestID)
        #expect(registers.first?.entryTime == commitTime)
        #expect(registers.first?.updatedAt == commitTime)
        #expect(registers.first?.captureTime == base)
    }

    @Test func failedRefreshEntryTimeSaveLeavesOrderUnchanged() throws {
        let store = try StorageFixtures.makeStore()
        try store.saveRegisterBin(.clipboardHistory(updatedAt: base))
        let oldest = try seed(store, boardID: RegisterBinIdentifiers.clipboardHistory, text: "Oldest", offset: 0)
        let newest = try seed(store, boardID: RegisterBinIdentifiers.clipboardHistory, text: "Newest", offset: 1)

        store.injectedSaveFailure = SaveError.failed
        #expect(throws: SaveError.failed) {
            try store.refreshEntryTime(id: oldest.id, at: base.addingTimeInterval(100))
        }

        let registers = try store.clipboardHistoryRegisters()
        #expect(registers.map(\.id) == [newest.id, oldest.id])
        #expect(registers.first(where: { $0.id == oldest.id })?.entryTime == oldest.entryTime)
        #expect(registers.first(where: { $0.id == oldest.id })?.updatedAt == oldest.updatedAt)
    }

    @Test func commitMovesRegisterToFrontOfItsRegisterBin() async throws {
        let store = try StorageFixtures.makeStore()
        try store.saveRegisterBin(.clipboardHistory(updatedAt: base))
        let oldest = try seed(store, boardID: RegisterBinIdentifiers.clipboardHistory, text: "Oldest", offset: 0)
        _ = try seed(store, boardID: RegisterBinIdentifiers.clipboardHistory, text: "Middle", offset: 1)
        _ = try seed(store, boardID: RegisterBinIdentifiers.clipboardHistory, text: "Newest", offset: 2)

        let pasteboard = FakePasteboard()
        let executor = CommitExecutor(
            pasteboard: pasteboard,
            toastPresenter: FakeToastPresenter(),
            recordOwnWrite: { _ in }
        )
        let overlayStore = OverlayStore(store: store, loader: SwiftDataRegisterLoader(container: store.container))
        let controller = OverlayController(
            store: overlayStore,
            menuController: AppMenuController(),
            commitExecutor: executor
        )

        await controller.commit(oldest)?.value

        #expect(pasteboard.writtenSnapshots == [.plainText("Oldest")])
        let registers = try store.clipboardHistoryRegisters()
        #expect(registers.map(\.text) == ["Oldest", "Newest", "Middle"])
        #expect(registers.first?.id == oldest.id)
        #expect(registers.first?.captureTime == oldest.captureTime)
        #expect(registers.first?.entryTime != oldest.entryTime)
    }

    @Test func failedCommitWriteLeavesOrderUnchanged() async throws {
        let store = try StorageFixtures.makeStore()
        try store.saveRegisterBin(.clipboardHistory(updatedAt: base))
        let oldest = try seed(store, boardID: RegisterBinIdentifiers.clipboardHistory, text: "Oldest", offset: 0)
        let newest = try seed(store, boardID: RegisterBinIdentifiers.clipboardHistory, text: "Newest", offset: 1)

        let pasteboard = FakePasteboard()
        pasteboard.writeError = .representationRejected(PasteboardTypeName.utf8PlainText)
        let executor = CommitExecutor(
            pasteboard: pasteboard,
            toastPresenter: FakeToastPresenter(),
            recordOwnWrite: { _ in }
        )
        let overlayStore = OverlayStore(store: store, loader: SwiftDataRegisterLoader(container: store.container))
        let controller = OverlayController(
            store: overlayStore,
            menuController: AppMenuController(),
            commitExecutor: executor
        )

        await controller.commit(oldest)?.value

        #expect(try store.clipboardHistoryRegisters().map(\.id) == [newest.id, oldest.id])
        #expect(try store.register(id: oldest.id)?.entryTime == oldest.entryTime)
    }
}
