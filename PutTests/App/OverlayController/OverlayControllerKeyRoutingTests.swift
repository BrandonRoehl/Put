import AppKit
import Carbon
import Foundation
import Testing

@testable import Put

struct OverlayControllerKeyRoutingTests {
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

    private func makeController(
        store: OverlayStore,
        flags: @escaping () -> NSEvent.ModifierFlags = { [] },
        plainTextModifier: PlainTextModifier = .shift,
        quickPasteModifier: PlainTextModifier = .command
    ) -> OverlayController {
        let executor = CommitExecutor(
            pasteboard: FakePasteboard(),
            toastPresenter: FakeToastPresenter(),
            recordOwnWrite: { _ in }
        )
        return OverlayController(
            store: store,
            menuController: AppMenuController(),
            commitExecutor: executor,
            plainTextModifier: plainTextModifier,
            quickPasteModifier: quickPasteModifier,
            modifierFlagsProvider: flags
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

    @Test func focusedSearchPassesTextEditingKeysToFieldWithoutDeletingOrCommitting() throws {
        let store = try makeStore()
        let alpha = try saveText("Alpha", at: 2, in: store)
        _ = try saveText("Beta", at: 1, in: store)

        var committedIDs: [UUID] = []
        let overlay = OverlayStore(store: store) { committedIDs.append($0.id) }
        overlay.markPresented()
        overlay.toggleSearch()
        overlay.setSearchFieldFocused(true)
        overlay.searchQuery = "alpha"
        let controller = makeController(store: overlay)

        let registerIDs = overlay.registers.map(\.id)
        let selectedID = overlay.selectedRegisterID
        #expect(selectedID == alpha.id)

        let backspace = try keyEvent(keyCode: 51, characters: "\u{7F}")
        #expect(controller.handleLocalKeyDown(backspace) === backspace)
        #expect(overlay.registers.map(\.id) == registerIDs)
        #expect(overlay.selectedRegisterID == selectedID)

        let leftArrow = try keyEvent(keyCode: 123)
        #expect(controller.handleLocalKeyDown(leftArrow) === leftArrow)
        #expect(overlay.selectedRegisterID == selectedID)

        let returnKey = try keyEvent(keyCode: 36, characters: "\r")
        #expect(controller.handleLocalKeyDown(returnKey) === returnKey)
        #expect(committedIDs.isEmpty)

        let characterKey = try keyEvent(keyCode: 0, characters: "a")
        #expect(controller.handleLocalKeyDown(characterKey) === characterKey)
    }

    @Test func focusedSearchKeepsSearchToggleAndQuickPasteShortcuts() throws {
        let store = try makeStore()
        _ = try saveText("Alpha One", at: 2, in: store)
        let beta = try saveText("Beta", at: 1, in: store)

        var committedIDs: [UUID] = []
        let overlay = OverlayStore(store: store) { committedIDs.append($0.id) }
        overlay.markPresented()
        overlay.toggleSearch()
        overlay.setSearchFieldFocused(true)
        overlay.searchQuery = "beta"
        let controller = makeController(store: overlay, flags: { [.command] })

        let quickPaste = try keyEvent(
            keyCode: UInt16(kVK_ANSI_1),
            characters: "1",
            modifiers: [.command]
        )
        #expect(controller.handleLocalKeyDown(quickPaste) == nil)
        #expect(committedIDs == [beta.id])

        let commandF = try keyEvent(
            keyCode: UInt16(kVK_ANSI_F),
            characters: "f",
            modifiers: [.command]
        )
        #expect(controller.handleLocalKeyDown(commandF) == nil)
        #expect(!overlay.isSearchExpanded)
        #expect(overlay.searchQuery.isEmpty)
    }

    @Test func focusedSearchEscapeExitsSearchThenDismissesOverlay() throws {
        let store = try makeStore()
        _ = try saveText("Alpha", at: 2, in: store)
        _ = try saveText("Beta", at: 1, in: store)

        let overlay = OverlayStore(store: store)
        overlay.markPresented()
        overlay.toggleSearch()
        overlay.setSearchFieldFocused(true)
        overlay.searchQuery = "alpha"
        let controller = makeController(store: overlay)

        let escape = try keyEvent(keyCode: 53, characters: "\u{1B}")
        #expect(controller.handleLocalKeyDown(escape) == nil)
        #expect(!overlay.isSearchExpanded)
        #expect(overlay.searchQuery.isEmpty)
        #expect(overlay.isPresented)

        #expect(controller.handleLocalKeyDown(escape) == nil)
        #expect(!overlay.isPresented)
    }

    @Test func expandingSearchImmediatelyRoutesEditingKeysToField() throws {
        let store = try makeStore()
        _ = try saveText("Alpha", at: 2, in: store)
        _ = try saveText("Beta", at: 1, in: store)

        let overlay = OverlayStore(store: store)
        overlay.markPresented()
        overlay.toggleSearch()
        #expect(overlay.isSearchFieldFocused)
        let controller = makeController(store: overlay)

        let backspace = try keyEvent(keyCode: 51, characters: "\u{7F}")
        #expect(controller.handleLocalKeyDown(backspace) === backspace)
        #expect(overlay.registers.count == 2)
    }

    @Test func focusedSearchKeepsShiftedDigitsForTheField() throws {
        let store = try makeStore()
        let alpha = try saveText("Alpha", at: 2, in: store)
        _ = try saveText("Beta", at: 1, in: store)

        var committedIDs: [UUID] = []
        let overlay = OverlayStore(store: store) { committedIDs.append($0.id) }
        overlay.markPresented()
        overlay.toggleSearch()
        let controller = makeController(
            store: overlay,
            flags: { [.shift] },
            plainTextModifier: .command,
            quickPasteModifier: .shift
        )

        let shiftedDigit = try keyEvent(
            keyCode: UInt16(kVK_ANSI_1),
            characters: "!",
            modifiers: [.shift]
        )
        #expect(controller.handleLocalKeyDown(shiftedDigit) === shiftedDigit)
        #expect(committedIDs.isEmpty)

        overlay.collapseSearch()
        #expect(controller.handleLocalKeyDown(shiftedDigit) == nil)
        #expect(committedIDs == [alpha.id])
    }

    @Test func registerShortcutsStillWorkWhenSearchFieldIsNotFocused() throws {
        let store = try makeStore()
        let alpha = try saveText("Alpha", at: 2, in: store)
        let beta = try saveText("Beta", at: 1, in: store)

        let overlay = OverlayStore(store: store)
        overlay.markPresented()
        overlay.setSearchFieldFocused(false)
        let controller = makeController(store: overlay)

        let rightArrow = try keyEvent(keyCode: 124)
        #expect(controller.handleLocalKeyDown(rightArrow) == nil)
        #expect(overlay.selectedRegisterID == beta.id)

        let backspace = try keyEvent(keyCode: 51, characters: "\u{7F}")
        #expect(controller.handleLocalKeyDown(backspace) == nil)
        #expect(overlay.registers.map(\.id) == [alpha.id])
        #expect(overlay.selectedRegisterID == alpha.id)
    }
}
