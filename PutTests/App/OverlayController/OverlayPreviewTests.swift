import AppKit
import Carbon
import Foundation
import Testing

@testable import Put

struct OverlayPreviewTests {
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
        modifiers: NSEvent.ModifierFlags = [],
        isARepeat: Bool = false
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
                isARepeat: isARepeat,
                keyCode: keyCode
            )
        )
    }

    private func mouseDown(at time: TimeInterval = 10) -> OverlayMouseDown {
        OverlayMouseDown(timestamp: time, location: CGPoint(x: 100, y: 100))
    }

    private func makeOverlay(
        _ store: SwiftDataPutStore,
        onCommit: @escaping (RegisterSnapshot) -> Void = { _ in }
    ) async throws -> (OverlayStore, RegisterSnapshot) {
        let alpha = try saveText("Alpha", at: 2, in: store)
        _ = try saveText("Beta", at: 1, in: store)
        let overlay = OverlayStore(
            store: store,
            loader: SwiftDataRegisterLoader(container: store.container),
            onCommit: onCommit
        )
        await overlay.presentForTesting()
        #expect(overlay.selectedRegisterID == alpha.id)
        return (overlay, alpha)
    }

    @Test func spaceOpensAndClosesPreviewForSelectedRegister() async throws {
        let store = try makeStore()
        let (overlay, alpha) = try await makeOverlay(store)
        let controller = makeController(store: overlay)

        let space = try keyEvent(keyCode: 49, characters: " ")
        #expect(controller.handleLocalKeyDown(space) == nil)
        #expect(overlay.isPreviewPresented)
        #expect(overlay.previewRegisterID == alpha.id)

        let secondSpace = try keyEvent(keyCode: 49, characters: " ")
        #expect(controller.handleLocalKeyDown(secondSpace) == nil)
        #expect(!overlay.isPreviewPresented)
    }

    @Test func spacedSpaceWithModifierDoesNotOpenPreview() async throws {
        let store = try makeStore()
        let (overlay, _) = try await makeOverlay(store)
        let controller = makeController(store: overlay)

        let shiftedSpace = try keyEvent(
            keyCode: 49,
            characters: " ",
            modifiers: [.shift]
        )
        #expect(controller.handleLocalKeyDown(shiftedSpace) === shiftedSpace)
        #expect(!overlay.isPreviewPresented)
    }

    @Test func focusedSearchReceivesSpaceAsText() async throws {
        let store = try makeStore()
        let (overlay, _) = try await makeOverlay(store)
        overlay.toggleSearch()
        let controller = makeController(store: overlay)

        let space = try keyEvent(keyCode: 49, characters: " ")
        #expect(controller.handleLocalKeyDown(space) === space)
        #expect(!overlay.isPreviewPresented)
    }

    @Test func arrowClosesPreviewThenMovesSelection() async throws {
        let store = try makeStore()
        let (overlay, _) = try await makeOverlay(store)
        let controller = makeController(store: overlay)
        let space = try keyEvent(keyCode: 49, characters: " ")
        _ = controller.handleLocalKeyDown(space)
        let selectedBefore = overlay.selectedRegisterID

        let rightArrow = try keyEvent(keyCode: 124)
        #expect(controller.handleLocalKeyDown(rightArrow) == nil)
        #expect(!overlay.isPreviewPresented)
        #expect(overlay.selectedRegisterID != selectedBefore)
    }

    @Test func returnClosesPreviewThenCommitsSelectedRegister() async throws {
        let store = try makeStore()
        var committedIDs: [UUID] = []
        let (overlay, alpha) = try await makeOverlay(store) { committedIDs.append($0.id) }
        let controller = makeController(store: overlay)
        let space = try keyEvent(keyCode: 49, characters: " ")
        _ = controller.handleLocalKeyDown(space)

        let returnKey = try keyEvent(keyCode: 36, characters: "\r")
        #expect(controller.handleLocalKeyDown(returnKey) == nil)
        await overlay.waitForPendingRegisterAction()
        #expect(!overlay.isPreviewPresented)
        #expect(committedIDs == [alpha.id])
    }

    @Test func deleteClosesPreviewThenDeletesSelectedRegister() async throws {
        let store = try makeStore()
        let (overlay, _) = try await makeOverlay(store)
        let controller = makeController(store: overlay)
        let space = try keyEvent(keyCode: 49, characters: " ")
        _ = controller.handleLocalKeyDown(space)

        let delete = try keyEvent(keyCode: 51, characters: "\u{7F}")
        #expect(controller.handleLocalKeyDown(delete) == nil)
        await overlay.loadVisibleRegistersForTesting()
        #expect(!overlay.isPreviewPresented)
        #expect(overlay.registers.count == 1)
    }

    @Test func escapeClosesPreviewBeforeLeavingOverlay() async throws {
        let store = try makeStore()
        let (overlay, _) = try await makeOverlay(store)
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

    @Test func dismissingOverlayAndSelectionChangesClosePreview() async throws {
        let store = try makeStore()
        let (overlay, _) = try await makeOverlay(store)

        overlay.togglePreview()
        #expect(overlay.isPreviewPresented)
        overlay.moveSelection(by: 1)
        #expect(!overlay.isPreviewPresented)

        overlay.togglePreview()
        #expect(overlay.isPreviewPresented)
        overlay.markDismissed()
        #expect(!overlay.isPreviewPresented)
    }

    @Test func spaceWithoutSelectionOpensNoPreview() async throws {
        let store = try makeStore()
        let overlay = OverlayStore(
            store: store,
            loader: SwiftDataRegisterLoader(container: store.container)
        )
        await overlay.presentForTesting()
        let controller = makeController(store: overlay)

        let space = try keyEvent(keyCode: 49, characters: " ")
        _ = controller.handleLocalKeyDown(space)
        #expect(!overlay.isPreviewPresented)
    }

    @Test func holdingSpaceRepeatDoesNotTogglePreview() async throws {
        let store = try makeStore()
        let (overlay, _) = try await makeOverlay(store)
        let controller = makeController(store: overlay)

        let space = try keyEvent(keyCode: 49, characters: " ")
        _ = controller.handleLocalKeyDown(space)
        #expect(overlay.isPreviewPresented)

        let repeatSpace = try keyEvent(
            keyCode: 49,
            characters: " ",
            isARepeat: true
        )
        #expect(controller.handleLocalKeyDown(repeatSpace) == nil)
        #expect(overlay.isPreviewPresented)

        #expect(controller.handleLocalKeyDown(repeatSpace) == nil)
        #expect(overlay.isPreviewPresented)

        let keyUpSpace = try keyEvent(keyCode: 49, characters: " ")
        _ = controller.handleLocalKeyDown(keyUpSpace)
        #expect(!overlay.isPreviewPresented)
    }

    @Test func registerBinRenameFieldReceivesSpaceAsText() async throws {
        let store = try makeStore()
        let (overlay, _) = try await makeOverlay(store)
        overlay.setEditingRegisterBinID(UUID())
        let controller = makeController(store: overlay)

        let space = try keyEvent(keyCode: 49, characters: " ")
        #expect(controller.handleLocalKeyDown(space) === space)
        #expect(!overlay.isPreviewPresented)
    }

    @Test func clickInsidePopoverKeepsOverlayAndPreviewOpen() async throws {
        let store = try makeStore()
        let (overlay, _) = try await makeOverlay(store)
        let controller = makeController(store: overlay)
        controller.present()
        await overlay.loadVisibleRegistersForTesting()
        defer { controller.dismiss() }
        overlay.togglePreview()
        #expect(overlay.isPreviewPresented)

        let popoverNumber = 424242
        overlay.setPreviewPopoverWindowNumber(popoverNumber)
        #expect(
            controller.mouseDownTarget(forWindowNumber: popoverNumber)
                == .previewPopover
        )
        controller.handleLocalMouseDown(
            windowNumber: popoverNumber,
            modifierFlags: [],
            mouseDown: mouseDown()
        )
        #expect(overlay.isPreviewPresented)
        #expect(controller.isOpen)
    }

    @Test func clickInsideFilterPopoverKeepsOverlayOpen() async throws {
        let store = try makeStore()
        let (overlay, _) = try await makeOverlay(store)
        let controller = makeController(store: overlay)
        controller.present()
        await overlay.loadVisibleRegistersForTesting()
        defer { controller.dismiss() }
        overlay.toggleSearch()

        let popoverNumber = 424243
        overlay.setFilterPopoverWindowNumber(popoverNumber)
        #expect(
            controller.mouseDownTarget(forWindowNumber: popoverNumber)
                == .filterPopover
        )
        controller.handleLocalMouseDown(
            windowNumber: popoverNumber,
            modifierFlags: [],
            mouseDown: mouseDown()
        )
        #expect(controller.isOpen)
        #expect(overlay.isSearchExpanded)

        controller.dismiss()
        overlay.setFilterPopoverWindowNumber(nil)
    }

    @Test func clickInPanelClosesPreviewAndExternalClickClosesOverlay() async throws {
        let store = try makeStore()
        let (overlay, _) = try await makeOverlay(store)
        let controller = makeController(store: overlay)
        controller.present()
        await overlay.loadVisibleRegistersForTesting()
        defer { controller.dismiss() }
        overlay.togglePreview()
        #expect(overlay.isPreviewPresented)

        let panelNumber = try #require(controller.panel?.windowNumber)
        #expect(controller.mouseDownTarget(forWindowNumber: panelNumber) == .panel)
        controller.handleLocalMouseDown(
            windowNumber: panelNumber,
            modifierFlags: [],
            mouseDown: mouseDown()
        )
        #expect(!overlay.isPreviewPresented)
        #expect(controller.isOpen)

        let externalNumber = panelNumber + 1
        #expect(
            controller.mouseDownTarget(forWindowNumber: externalNumber) == .outside
        )
        controller.handleLocalMouseDown(
            windowNumber: externalNumber,
            modifierFlags: [],
            mouseDown: mouseDown(at: 10.2)
        )
        #expect(!controller.isOpen)
    }

    @Test func clickingAnotherCardClosesPreviewThenSelectsThatCard() async throws {
        let store = try makeStore()
        var committedIDs: [UUID] = []
        let (overlay, alpha) = try await makeOverlay(store) { committedIDs.append($0.id) }
        let beta = try #require(
            overlay.visibleRegisters.first(where: { $0.id != alpha.id })
        )
        let controller = makeController(store: overlay)
        controller.present()
        await overlay.loadVisibleRegistersForTesting()
        defer { controller.dismiss() }
        overlay.togglePreview()
        #expect(overlay.isPreviewPresented)

        let panelNumber = try #require(controller.panel?.windowNumber)
        controller.handleLocalMouseDown(
            windowNumber: panelNumber,
            modifierFlags: [],
            mouseDown: mouseDown()
        )
        #expect(!overlay.isPreviewPresented)
        overlay.selectByClick(registerID: beta.id)
        #expect(overlay.selectedRegisterID == beta.id)
        #expect(overlay.selectedRegisterIDs == [beta.id])
        #expect(committedIDs.isEmpty)
    }

    @Test func openPreviewFromContextMenuPreservesMultiSelectionAndFocusesClickedCard() async throws
    {
        let store = try makeStore()
        let (overlay, alpha) = try await makeOverlay(store)
        let beta = try #require(
            overlay.visibleRegisters.first(where: { $0.id != alpha.id })
        )
        overlay.extendSelection(to: beta.id)
        #expect(overlay.selectedRegisterIDs == [alpha.id, beta.id])
        #expect(overlay.selectedRegisterID == beta.id)

        let target = overlay.prepareContextMenu(for: alpha.id)
        #expect(target.selection.selectedIDs == [alpha.id, beta.id])
        #expect(target.selection.focusedID == alpha.id)
        overlay.openPreview(for: alpha.id)
        #expect(overlay.isPreviewPresented)
        #expect(overlay.previewRegisterID == alpha.id)
        #expect(overlay.selectedRegisterIDs == [alpha.id, beta.id])
        #expect(overlay.selectedRegisterID == alpha.id)
    }
}
