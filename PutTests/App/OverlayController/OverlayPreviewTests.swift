import AppKit
import Carbon
import Foundation
import Testing

@testable import Put

struct OverlayPreviewTests {
    private let base = CaptureTestSupport.baseTime
    private let historyID = PutboardIdentifiers.clipboardHistory

    private func makeStore() throws -> SwiftDataPutStore {
        let store = try StorageFixtures.makeStore()
        try store.savePutboard(.clipboardHistory(updatedAt: base))
        return store
    }

    private func saveText(
        _ text: String,
        at time: TimeInterval,
        in store: SwiftDataPutStore
    ) throws -> RegisterSnapshot {
        let date = base.addingTimeInterval(time)
        let register = RegisterSnapshot(
            id: UUID(),
            putboardID: historyID,
            kind: .text,
            text: text,
            isSyncEligible: true,
            captureTime: date,
            entryTime: date,
            updatedAt: date
        )
        try store.saveRegister(register)
        return register
    }

    private func makeController(store: OverlayStore) -> OverlayController {
        let executor = CommitExecutor(
            pasteboard: FakePasteboard(),
            toastPresenter: FakeToastPresenter(),
            recordOwnWrite: { _ in }
        )
        return OverlayController(
            store: store,
            menuController: AppMenuController(),
            commitExecutor: executor,
            plainTextModifier: .shift,
            quickPasteModifier: .command,
            modifierFlagsProvider: { [] }
        )
    }

    private func keyEvent(
        keyCode: UInt16,
        characters: String = "",
        modifiers: NSEvent.ModifierFlags = []
    ) throws -> NSEvent {
        try #require(
            NSEvent.keyEvent(
                with: .keyDown,
                location: .zero,
                modifierFlags: modifiers,
                timestamp: 0,
                windowNumber: 0,
                context: nil,
                characters: characters,
                charactersIgnoringModifiers: characters,
                isARepeat: false,
                keyCode: keyCode
            )
        )
    }

    private func makeOverlay(
        _ store: SwiftDataPutStore,
        onCommit: @escaping (RegisterSnapshot) -> Void = { _ in }
    ) throws -> (OverlayStore, RegisterSnapshot) {
        let alpha = try saveText("Alpha", at: 2, in: store)
        _ = try saveText("Beta", at: 1, in: store)
        let overlay = OverlayStore(store: store, onCommit: onCommit)
        overlay.markPresented()
        #expect(overlay.selectedRegisterID == alpha.id)
        return (overlay, alpha)
    }

    @Test func spaceOpensAndClosesPreviewForSelectedRegister() throws {
        let store = try makeStore()
        let (overlay, alpha) = try makeOverlay(store)
        let controller = makeController(store: overlay)

        let space = try keyEvent(keyCode: 49, characters: " ")
        #expect(controller.handleLocalKeyDown(space) == nil)
        #expect(overlay.isPreviewPresented)
        #expect(overlay.previewRegisterID == alpha.id)

        let secondSpace = try keyEvent(keyCode: 49, characters: " ")
        #expect(controller.handleLocalKeyDown(secondSpace) == nil)
        #expect(!overlay.isPreviewPresented)
    }

    @Test func spacedSpaceWithModifierDoesNotOpenPreview() throws {
        let store = try makeStore()
        let (overlay, _) = try makeOverlay(store)
        let controller = makeController(store: overlay)

        let shiftedSpace = try keyEvent(
            keyCode: 49,
            characters: " ",
            modifiers: [.shift]
        )
        #expect(controller.handleLocalKeyDown(shiftedSpace) === shiftedSpace)
        #expect(!overlay.isPreviewPresented)
    }

    @Test func focusedSearchReceivesSpaceAsText() throws {
        let store = try makeStore()
        let (overlay, _) = try makeOverlay(store)
        overlay.toggleSearch()
        let controller = makeController(store: overlay)

        let space = try keyEvent(keyCode: 49, characters: " ")
        #expect(controller.handleLocalKeyDown(space) === space)
        #expect(!overlay.isPreviewPresented)
    }

    @Test func arrowClosesPreviewThenMovesSelection() throws {
        let store = try makeStore()
        let (overlay, _) = try makeOverlay(store)
        let controller = makeController(store: overlay)
        let space = try keyEvent(keyCode: 49, characters: " ")
        _ = controller.handleLocalKeyDown(space)
        let selectedBefore = overlay.selectedRegisterID

        let rightArrow = try keyEvent(keyCode: 124)
        #expect(controller.handleLocalKeyDown(rightArrow) == nil)
        #expect(!overlay.isPreviewPresented)
        #expect(overlay.selectedRegisterID != selectedBefore)
    }

    @Test func returnClosesPreviewThenCommitsSelectedRegister() throws {
        let store = try makeStore()
        var committedIDs: [UUID] = []
        let (overlay, alpha) = try makeOverlay(store) { committedIDs.append($0.id) }
        let controller = makeController(store: overlay)
        let space = try keyEvent(keyCode: 49, characters: " ")
        _ = controller.handleLocalKeyDown(space)

        let returnKey = try keyEvent(keyCode: 36, characters: "\r")
        #expect(controller.handleLocalKeyDown(returnKey) == nil)
        #expect(!overlay.isPreviewPresented)
        #expect(committedIDs == [alpha.id])
    }

    @Test func deleteClosesPreviewThenDeletesSelectedRegister() throws {
        let store = try makeStore()
        let (overlay, _) = try makeOverlay(store)
        let controller = makeController(store: overlay)
        let space = try keyEvent(keyCode: 49, characters: " ")
        _ = controller.handleLocalKeyDown(space)

        let delete = try keyEvent(keyCode: 51, characters: "\u{7F}")
        #expect(controller.handleLocalKeyDown(delete) == nil)
        #expect(!overlay.isPreviewPresented)
        #expect(overlay.registers.count == 1)
    }

    @Test func escapeClosesPreviewBeforeLeavingOverlay() throws {
        let store = try makeStore()
        let (overlay, _) = try makeOverlay(store)
        let controller = makeController(store: overlay)
        let space = try keyEvent(keyCode: 49, characters: " ")
        _ = controller.handleLocalKeyDown(space)

        let escape = try keyEvent(keyCode: 53, characters: "\u{1B}")
        #expect(controller.handleLocalKeyDown(escape) == nil)
        #expect(!overlay.isPreviewPresented)
        #expect(overlay.isPresented)

        #expect(controller.handleLocalKeyDown(escape) == nil)
        #expect(!overlay.isPresented)
    }

    @Test func dismissingOverlayAndSelectionChangesClosePreview() throws {
        let store = try makeStore()
        let (overlay, _) = try makeOverlay(store)

        overlay.togglePreview()
        #expect(overlay.isPreviewPresented)
        overlay.moveSelection(by: 1)
        #expect(!overlay.isPreviewPresented)

        overlay.togglePreview()
        #expect(overlay.isPreviewPresented)
        overlay.markDismissed()
        #expect(!overlay.isPreviewPresented)
    }

    @Test func spaceWithoutSelectionOpensNoPreview() throws {
        let store = try makeStore()
        let overlay = OverlayStore(store: store)
        overlay.markPresented()
        let controller = makeController(store: overlay)

        let space = try keyEvent(keyCode: 49, characters: " ")
        _ = controller.handleLocalKeyDown(space)
        #expect(!overlay.isPreviewPresented)
    }
}
