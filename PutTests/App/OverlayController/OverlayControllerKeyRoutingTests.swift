import AppKit
import Carbon
import Foundation
import Testing

@testable import Put

struct OverlayControllerKeyRoutingTests {
    private let base = CaptureTestSupport.baseTime
    private let historyID = RegisterBinIdentifiers.clipboardHistory

    private func makeStore() throws -> SwiftDataPutStore {
        let store = try StorageFixtures.makeStore()
        try store.saveRegisterBin(.clipboardHistory(updatedAt: base))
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
            registerBinID: historyID,
            kind: .text,
            text: text,
            snapshotPayload: try JSONEncoder().encode(PasteboardSnapshot.plainText(text)),
            isSyncEligible: true,
            captureTime: date,
            entryTime: date,
            updatedAt: date
        )
        try store.saveRegister(register)
        return register
    }

    private func makeOverlay(
        store: SwiftDataPutStore,
        onCommit: ((RegisterSnapshot) -> Void)? = nil
    ) -> OverlayStore {
        OverlayStore(
            store: store,
            loader: SwiftDataRegisterLoader(container: store.container),
            onCommit: onCommit
        )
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
        windowNumber: Int = 0,
        modifiers: NSEvent.ModifierFlags = []
    ) throws -> NSEvent {
        try #require(
            NSEvent.keyEvent(
                with: .keyDown,
                location: .zero,
                modifierFlags: modifiers,
                timestamp: 0,
                windowNumber: windowNumber,
                context: nil,
                characters: characters,
                charactersIgnoringModifiers: characters,
                isARepeat: false,
                keyCode: keyCode
            )
        )
    }

    @Test func anotherPutWindowKeepsItsKeysAndSuspendsQuickPaste() throws {
        let registrar = FakeHotKeyRegistrar()
        let controller = OverlayController(
            store: OverlayStore(loader: LocalRegisterLoader()),
            menuController: AppMenuController(),
            commitExecutor: CommitExecutor(
                pasteboard: FakePasteboard(), toastPresenter: FakeToastPresenter(),
                recordOwnWrite: { _ in }
            ),
            quickPasteRegistrar: registrar
        )
        controller.present()
        defer { controller.dismiss() }
        let panel = try #require(controller.panel)
        let settings = NSPanel(
            contentRect: NSRect(x: 100, y: 400, width: 200, height: 100),
            styleMask: [.titled, .nonactivatingPanel], backing: .buffered, defer: false
        )
        defer { settings.orderOut(nil) }
        settings.makeKeyAndOrderFront(nil)
        #expect(registrar.actions.isEmpty)
        for code: UInt16 in [51, 36, 53, 49, 124] {
            let event = try keyEvent(keyCode: code, windowNumber: settings.windowNumber)
            #expect(controller.handleLocalKeyDown(event) === event)
        }
        #expect(controller.isOpen)
        panel.makeKeyAndOrderFront(nil)
        #expect(registrar.actions.count == 10)
        registrar.fire(id: GlobalHotKeyID.dismissOverlay)
        #expect(!controller.isOpen)
        #expect(registrar.actions.isEmpty)
    }

    @Test func focusedSearchPassesTextEditingKeysToFieldWithoutDeletingOrCommitting() async throws {
        let store = try makeStore()
        let alpha = try saveText("Alpha", at: 2, in: store)
        _ = try saveText("Beta", at: 1, in: store)

        var committedIDs: [UUID] = []
        let overlay = makeOverlay(store: store) { committedIDs.append($0.id) }
        await overlay.presentForTesting()
        overlay.toggleSearch()
        overlay.setSearchFieldFocused(true)
        await overlay.updateSearchForTesting("alpha")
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

        let copy = try keyEvent(keyCode: UInt16(kVK_ANSI_C), characters: "c", modifiers: .command)
        #expect(controller.handleLocalKeyDown(copy) === copy)
        #expect(committedIDs.isEmpty)

        let characterKey = try keyEvent(keyCode: 0, characters: "a")
        #expect(controller.handleLocalKeyDown(characterKey) === characterKey)
    }

    @Test func focusedSearchKeepsSearchToggleAndQuickPasteShortcuts() async throws {
        let store = try makeStore()
        _ = try saveText("Alpha One", at: 2, in: store)
        let beta = try saveText("Beta", at: 1, in: store)

        var committedIDs: [UUID] = []
        let overlay = makeOverlay(store: store) { committedIDs.append($0.id) }
        await overlay.presentForTesting()
        overlay.toggleSearch()
        overlay.setSearchFieldFocused(true)
        await overlay.updateSearchForTesting("beta")
        let controller = makeController(store: overlay, flags: { [.command] })

        let quickPaste = try keyEvent(
            keyCode: UInt16(kVK_ANSI_1),
            characters: "1",
            modifiers: [.command]
        )
        #expect(controller.handleLocalKeyDown(quickPaste) == nil)
        await overlay.waitForPendingRegisterAction()
        await controller.waitForPendingCommit()
        #expect(committedIDs == [beta.id])

        let commandF = try keyEvent(
            keyCode: UInt16(kVK_ANSI_F),
            characters: "f",
            modifiers: [.command]
        )
        #expect(controller.handleLocalKeyDown(commandF) == nil)
        await overlay.waitForPendingSummaryLoad()
        #expect(!overlay.isSearchExpanded)
        #expect(overlay.searchQuery.isEmpty)
    }

    @Test func focusedSearchEscapeExitsSearchThenDismissesOverlay() async throws {
        let store = try makeStore()
        _ = try saveText("Alpha", at: 2, in: store)
        _ = try saveText("Beta", at: 1, in: store)

        let overlay = makeOverlay(store: store)
        await overlay.presentForTesting()
        overlay.toggleSearch()
        overlay.setSearchFieldFocused(true)
        await overlay.updateSearchForTesting("alpha")
        let controller = makeController(store: overlay)

        let escape = try keyEvent(keyCode: 53, characters: "\u{1B}")
        #expect(controller.handleLocalKeyDown(escape) == nil)
        await overlay.waitForPendingSummaryLoad()
        #expect(!overlay.isSearchExpanded)
        #expect(overlay.searchQuery.isEmpty)
        #expect(overlay.isPresented)

        #expect(controller.handleLocalKeyDown(escape) == nil)
        #expect(!overlay.isPresented)
    }

    @Test func escapeDismissesSuggestionListBeforeSearch() async throws {
        let store = try makeStore()
        _ = try saveText("Alpha", at: 2, in: store)
        let overlay = makeOverlay(store: store)
        await overlay.presentForTesting()
        overlay.toggleSearch()
        overlay.setSearchFieldFocused(true)
        await overlay.updateSearchForTesting("a")
        overlay.setSuggestionListPresented(true)
        let controller = makeController(store: overlay)

        let token = overlay.suggestionListDismissToken
        let escape = try keyEvent(keyCode: 53, characters: "\u{1B}")
        #expect(controller.handleLocalKeyDown(escape) == nil)
        #expect(overlay.isSearchExpanded)
        #expect(overlay.suggestionListDismissToken > token)
        #expect(!overlay.isSuggestionListPresented)

        #expect(controller.handleLocalKeyDown(escape) == nil)
        await overlay.waitForPendingSummaryLoad()
        #expect(!overlay.isSearchExpanded)
    }

    @Test func escapeDismissesFilterPopoverBeforeSearch() async throws {
        let store = try makeStore()
        _ = try saveText("Alpha", at: 2, in: store)
        let overlay = makeOverlay(store: store)
        await overlay.presentForTesting()
        overlay.toggleSearch()
        overlay.setSearchFieldFocused(true)
        overlay.setFilterPopoverPresented(true)
        let controller = makeController(store: overlay)

        let token = overlay.filterPopoverDismissToken
        let escape = try keyEvent(keyCode: 53, characters: "\u{1B}")
        #expect(controller.handleLocalKeyDown(escape) == nil)
        #expect(overlay.isSearchExpanded)
        #expect(overlay.filterPopoverDismissToken > token)
        #expect(!overlay.isFilterPopoverPresented)
    }

    @Test func unfocusedExpandedSearchCmdFFocusesWithoutClearingQuery() async throws {
        let store = try makeStore()
        _ = try saveText("Alpha", at: 2, in: store)
        let overlay = makeOverlay(store: store)
        await overlay.presentForTesting()
        overlay.toggleSearch()
        overlay.setSearchFieldFocused(false)
        await overlay.updateSearchForTesting("alpha")
        let controller = makeController(store: overlay)

        let focusToken = overlay.searchFocusToken
        let commandF = try keyEvent(
            keyCode: UInt16(kVK_ANSI_F),
            characters: "f",
            modifiers: [.command]
        )
        #expect(controller.handleLocalKeyDown(commandF) == nil)
        #expect(overlay.isSearchExpanded)
        #expect(overlay.searchQuery == "alpha")
        #expect(overlay.searchFocusToken > focusToken)
    }

    @Test func typingWhileExpandedSearchIsUnfocusedFocusesAndQueuesText() async throws {
        let store = try makeStore()
        _ = try saveText("Alpha", at: 2, in: store)
        let overlay = makeOverlay(store: store)
        await overlay.presentForTesting()
        overlay.toggleSearch()
        overlay.setSearchFieldFocused(false)
        await overlay.updateSearchForTesting("alpha")
        let controller = makeController(store: overlay)

        let focusToken = overlay.searchFocusToken
        let typedToken = overlay.searchTypedTextToken
        let characterKey = try keyEvent(keyCode: 0, characters: "x")
        #expect(controller.handleLocalKeyDown(characterKey) == nil)
        #expect(overlay.isSearchExpanded)
        #expect(overlay.searchQuery == "alpha")
        #expect(overlay.searchFocusToken > focusToken)
        #expect(overlay.searchTypedTextToken > typedToken)
        #expect(overlay.takePendingSearchTypedText() == "x")
        #expect(overlay.takePendingSearchTypedText().isEmpty)
    }

    @Test func expandingSearchImmediatelyRoutesEditingKeysToField() async throws {
        let store = try makeStore()
        _ = try saveText("Alpha", at: 2, in: store)
        _ = try saveText("Beta", at: 1, in: store)

        let overlay = makeOverlay(store: store)
        await overlay.presentForTesting()
        overlay.toggleSearch()
        #expect(overlay.isSearchFieldFocused)
        let controller = makeController(store: overlay)

        let backspace = try keyEvent(keyCode: 51, characters: "\u{7F}")
        #expect(controller.handleLocalKeyDown(backspace) === backspace)
        #expect(overlay.registers.count == 2)
    }

    @Test func focusedSearchKeepsShiftedDigitsForTheField() async throws {
        let store = try makeStore()
        let alpha = try saveText("Alpha", at: 2, in: store)
        _ = try saveText("Beta", at: 1, in: store)

        var committedIDs: [UUID] = []
        let overlay = makeOverlay(store: store) { committedIDs.append($0.id) }
        await overlay.presentForTesting()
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
        await overlay.waitForPendingRegisterAction()
        await controller.waitForPendingCommit()
        #expect(committedIDs == [alpha.id])
    }

    @Test(arguments: [true, false])
    func commandCCopiesAndEnterDirectPastesFocusedRegister(isCopy: Bool) async throws {
        let store = try makeStore()
        let alpha = try saveText("Alpha", at: 2, in: store)
        let beta = try saveText("Beta", at: 1, in: store)
        try store.setDirectPasteEnabled(true)
        let harness = try DirectPasteHarness(store: store)
        harness.accessibility.trusted = true
        harness.previousApp.frontmost = true
        let overlay = makeOverlay(store: store)
        let controller = OverlayController(
            store: overlay,
            menuController: AppMenuController(),
            commitExecutor: harness.commitExecutor,
            directPaste: harness.coordinator,
            modifierFlagsProvider: { isCopy ? .command : [] },
            frontmostTarget: { PreviousAppTarget(harness.previousApp) }
        )
        overlay.onCommit = { [weak controller] register in
            controller?.commit(register, canCommitValidated: true)
        }
        await overlay.presentForTesting()
        overlay.extendSelectionNext()

        let event = try isCopy
            ? keyEvent(keyCode: UInt16(kVK_ANSI_C), characters: "c", modifiers: .command)
            : keyEvent(keyCode: UInt16(kVK_Return), characters: "\r")
        #expect(controller.handleLocalKeyDown(event) == nil)
        await overlay.waitForPendingRegisterAction()
        await controller.waitForPendingCommit()

        #expect(harness.pasteboard.writtenSnapshots == [.plainText("Beta")])
        #expect(harness.accessibility.isTrustedCalls == (isCopy ? 0 : 1))
        #expect(harness.poster.postCount == (isCopy ? 0 : 1))
        #expect(!overlay.isPresented)
        #expect(try store.clipboardHistoryRegisters().map(\.id) == [beta.id, alpha.id])
    }

    @Test func registerShortcutsStillWorkWhenSearchFieldIsNotFocused() async throws {
        let store = try makeStore()
        let alpha = try saveText("Alpha", at: 2, in: store)
        let beta = try saveText("Beta", at: 1, in: store)

        let overlay = makeOverlay(store: store)
        await overlay.presentForTesting()
        overlay.setSearchFieldFocused(false)
        let controller = makeController(store: overlay)

        let rightArrow = try keyEvent(keyCode: 124)
        #expect(controller.handleLocalKeyDown(rightArrow) == nil)
        #expect(overlay.selectedRegisterID == beta.id)

        let backspace = try keyEvent(keyCode: 51, characters: "\u{7F}")
        #expect(controller.handleLocalKeyDown(backspace) == nil)
        await overlay.loadVisibleRegistersForTesting()
        #expect(overlay.registers.map(\.id) == [alpha.id])
        #expect(overlay.selectedRegisterID == alpha.id)
    }
    @Test func typingWhileSearchClosedExpandsSearchWithSeedText() async throws {
        let store = try makeStore()
        _ = try saveText("Alpha", at: 2, in: store)
        _ = try saveText("Beta", at: 1, in: store)

        let overlay = makeOverlay(store: store)
        await overlay.presentForTesting()
        #expect(!overlay.isSearchExpanded)
        let controller = makeController(store: overlay)

        let letter = try keyEvent(keyCode: 11, characters: "b")
        #expect(controller.handleLocalKeyDown(letter) == nil)
        #expect(overlay.isSearchExpanded)
        #expect(overlay.searchSeedText == "b")
        #expect(overlay.searchQuery == "b")
        await overlay.loadVisibleRegistersForTesting()
        #expect(overlay.visibleRegisters.map(\.text) == ["Beta"])
    }

    @Test func modifiedTypingStillUsesRegisterShortcutsWhenSearchClosed() async throws {
        let store = try makeStore()
        _ = try saveText("Alpha", at: 2, in: store)
        _ = try saveText("Beta", at: 1, in: store)

        let overlay = makeOverlay(store: store)
        await overlay.presentForTesting()
        let controller = makeController(store: overlay)

        let commandC = try keyEvent(
            keyCode: UInt16(kVK_ANSI_C),
            characters: "c",
            modifiers: .command
        )
        #expect(controller.handleLocalKeyDown(commandC) == nil)
        #expect(!overlay.isSearchExpanded)
        #expect(overlay.searchQuery.isEmpty)
    }
}
