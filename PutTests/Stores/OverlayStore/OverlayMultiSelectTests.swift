import AppKit
import Carbon
import Foundation
import Testing

@testable import Put

struct OverlayMultiSelectTests {
    private let base = CaptureTestSupport.baseTime
    private let historyID = RegisterBinIdentifiers.clipboardHistory

    private func makeStore(texts: [String]) throws -> (
        store: SwiftDataPutStore,
        ids: [UUID]
    ) {
        let store = try StorageFixtures.makeStore()
        try store.saveRegisterBin(.clipboardHistory(updatedAt: base))
        var ids: [UUID] = []
        for (index, text) in texts.enumerated() {
            let date = base.addingTimeInterval(Double(texts.count - index))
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
            ids.append(register.id)
        }
        return (store, ids)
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

    // MARK: - Pure selection transitions

    @Test func pureSelectionMaintainsFocusAndAnchorInvariants() {
        let a = UUID()
        let b = UUID()
        let c = UUID()
        let d = UUID()
        let e = UUID()
        let visible = [a, b, c, d, e]
        var selection = RegisterSelection()

        #expect(selection.isEmpty)
        #expect(selection.focusedID == nil)
        #expect(selection.anchorID == nil)

        selection.selectOnly(b)
        #expect(selection.selectedIDs == [b])
        #expect(selection.focusedID == b)
        #expect(selection.anchorID == b)

        selection.toggle(c, visibleIDs: visible)
        #expect(selection.selectedIDs == [b, c])
        #expect(selection.focusedID == c)
        #expect(selection.anchorID == c)

        selection.toggle(b, visibleIDs: visible)
        #expect(selection.selectedIDs == [c])
        #expect(selection.focusedID == c)
        #expect(selection.anchorID == c)

        selection.toggle(c, visibleIDs: visible)
        #expect(selection.isEmpty)
        #expect(selection.focusedID == nil)
        #expect(selection.anchorID == nil)
        #expect(selection.orderedSelectedIDs(in: visible).isEmpty)
    }

    @Test func pureSelectionToggleReplacesRemovedFocusInVisibleOrder() {
        let a = UUID()
        let b = UUID()
        let c = UUID()
        let d = UUID()
        let e = UUID()
        let visible = [a, b, c, d, e]
        var selection = RegisterSelection()

        selection.selectOnly(c)
        selection.toggle(a, visibleIDs: visible)
        selection.toggle(e, visibleIDs: visible)
        selection.toggle(c, visibleIDs: visible)
        selection.toggle(c, visibleIDs: visible)
        #expect(selection.selectedIDs == [a, c, e])
        #expect(selection.focusedID == c)

        selection.toggle(c, visibleIDs: visible)
        #expect(selection.selectedIDs == [a, e])
        #expect(selection.focusedID == e)

        selection.selectOnly(c)
        selection.toggle(a, visibleIDs: visible)
        #expect(selection.focusedID == a)
        selection.toggle(a, visibleIDs: visible)
        #expect(selection.focusedID == c)
        #expect(selection.selectedIDs == [c])

        selection.toggle(c, visibleIDs: visible)
        #expect(selection.isEmpty)
        #expect(selection.focusedID == nil)
    }

    @Test func pureSelectionRangeKeepsAnchorAcrossConsecutiveShiftsAndPlainMoveCollapses() {
        let a = UUID()
        let b = UUID()
        let c = UUID()
        let d = UUID()
        let e = UUID()
        let visible = [a, b, c, d, e]
        var selection = RegisterSelection()

        selection.selectOnly(b)
        selection.extendRange(to: d, visibleIDs: visible)
        #expect(selection.selectedIDs == [b, c, d])
        #expect(selection.focusedID == d)
        #expect(selection.anchorID == b)
        #expect(selection.orderedSelectedIDs(in: visible) == [b, c, d])

        selection.extendRange(to: e, visibleIDs: visible)
        #expect(selection.selectedIDs == [b, c, d, e])
        #expect(selection.focusedID == e)
        #expect(selection.anchorID == b)

        selection.extendRange(to: a, visibleIDs: visible)
        #expect(selection.selectedIDs == [a, b])
        #expect(selection.focusedID == a)
        #expect(selection.anchorID == b)

        selection.extendRange(by: 1, visibleIDs: visible)
        #expect(selection.selectedIDs == [b])
        #expect(selection.focusedID == b)
        #expect(selection.anchorID == b)

        selection.extendRange(by: 2, visibleIDs: visible)
        #expect(selection.selectedIDs == [b, c, d])
        #expect(selection.focusedID == d)
        #expect(selection.anchorID == b)

        selection.moveFocus(by: 1, visibleIDs: visible)
        #expect(selection.selectedIDs == [e])
        #expect(selection.focusedID == e)
        #expect(selection.anchorID == e)

        selection.extendRange(to: c, visibleIDs: visible)
        #expect(selection.selectedIDs == [c, d, e])
        #expect(selection.focusedID == c)
        #expect(selection.anchorID == e)

        selection.collapseToFocus()
        #expect(selection.selectedIDs == [c])
        #expect(selection.focusedID == c)
        #expect(selection.anchorID == c)

        selection.extendRange(by: -1, visibleIDs: visible)
        #expect(selection.selectedIDs == [b, c])
        #expect(selection.focusedID == b)
        #expect(selection.anchorID == c)
    }

    // MARK: - OverlayStore selection with in-memory storage

    @Test func singleSelectionAPIsStayInSyncWithSelectedSet() async throws {
        let (store, ids) = try makeStore(texts: ["A", "B", "C"])
        let overlay = makeOverlay(store: store)

        await overlay.presentForTesting()
        #expect(overlay.selectedRegisterID == ids[0])
        #expect(overlay.selectedRegisterIDs == [ids[0]])
        #expect(overlay.isRegisterSelected(ids[0]))
        #expect(overlay.isRegisterFocused(ids[0]))
        #expect(!overlay.isRegisterSelected(ids[1]))

        overlay.selectNext()
        #expect(overlay.selectedRegisterID == ids[1])
        #expect(overlay.selectedRegisterIDs == [ids[1]])

        overlay.setSelectedRegisterID(ids[2])
        #expect(overlay.selectedRegisterID == ids[2])
        #expect(overlay.selectedRegisterIDs == [ids[2]])

        overlay.selectPrevious()
        #expect(overlay.selectedRegisterID == ids[1])
        #expect(overlay.selectedRegisterIDs == [ids[1]])
    }

    @Test func cmdToggleAddsRemovesAndMovesFocusWithoutCommitting() async throws {
        let (store, ids) = try makeStore(texts: ["A", "B", "C", "D", "E"])
        var committed: [UUID] = []
        let overlay = makeOverlay(store: store) { committed.append($0.id) }
        await overlay.presentForTesting()

        overlay.toggleSelection(registerID: ids[2])
        #expect(overlay.selectedRegisterIDs == [ids[0], ids[2]])
        #expect(overlay.selectedRegisterIDsInVisibleOrder == [ids[0], ids[2]])
        #expect(overlay.selectedRegisterID == ids[2])
        #expect(!overlay.isRegisterFocused(ids[0]))

        overlay.toggleSelection(registerID: ids[4])
        #expect(overlay.selectedRegisterIDs == [ids[0], ids[2], ids[4]])
        #expect(overlay.selectedRegisterID == ids[4])

        overlay.toggleSelection(registerID: ids[4])
        #expect(overlay.selectedRegisterIDs == [ids[0], ids[2]])
        #expect(overlay.selectedRegisterID == ids[2])

        overlay.toggleSelection(registerID: ids[0])
        #expect(overlay.selectedRegisterIDs == [ids[2]])
        #expect(overlay.selectedRegisterID == ids[2])

        overlay.toggleSelection(registerID: ids[2])
        #expect(overlay.selectedRegisterIDs.isEmpty)
        #expect(overlay.selectedRegisterID == nil)
        #expect(committed.isEmpty)
    }

    @Test func toggleRemovingFocusedPicksVisibleSuccessorElsePredecessor() async throws {
        let (store, ids) = try makeStore(texts: ["A", "B", "C", "D", "E"])
        let overlay = makeOverlay(store: store)
        await overlay.presentForTesting()

        overlay.selectNext()
        overlay.selectNext()
        overlay.toggleSelection(registerID: ids[4])
        overlay.toggleSelection(registerID: ids[0])
        overlay.toggleSelection(registerID: ids[2])
        overlay.toggleSelection(registerID: ids[2])
        #expect(overlay.selectedRegisterIDs == [ids[0], ids[2], ids[4]])
        #expect(overlay.selectedRegisterID == ids[2])

        overlay.toggleSelection(registerID: ids[2])
        #expect(overlay.selectedRegisterIDs == [ids[0], ids[4]])
        #expect(overlay.selectedRegisterID == ids[4])

        var selection = RegisterSelection()
        selection.selectOnly(ids[0])
        selection.toggle(ids[2], visibleIDs: ids)
        #expect(selection.focusedID == ids[2])
        selection.toggle(ids[2], visibleIDs: ids)
        #expect(selection.selectedRegisterIDs(orderedBy: ids) == [ids[0]])
        #expect(selection.focusedID == ids[0])
    }

    @Test func shiftClickSelectsContiguousVisibleRangeFromAnchorAndPlainArrowsCollapse() async throws {
        let (store, ids) = try makeStore(texts: ["A", "B", "C", "D", "E"])
        let overlay = makeOverlay(store: store)
        await overlay.presentForTesting()

        overlay.extendSelection(to: ids[2])
        #expect(overlay.selectedRegisterIDsInVisibleOrder == [ids[0], ids[1], ids[2]])
        #expect(overlay.selectedRegisterID == ids[2])

        overlay.extendSelection(to: ids[4])
        #expect(overlay.selectedRegisterIDsInVisibleOrder == [
            ids[0], ids[1], ids[2], ids[3], ids[4],
        ])
        #expect(overlay.selectedRegisterID == ids[4])

        overlay.extendSelection(to: ids[1])
        #expect(overlay.selectedRegisterIDsInVisibleOrder == [ids[0], ids[1]])
        #expect(overlay.selectedRegisterID == ids[1])

        overlay.selectNext()
        #expect(overlay.selectedRegisterIDsInVisibleOrder == [ids[2]])
        #expect(overlay.selectedRegisterID == ids[2])

        overlay.extendSelection(to: ids[4])
        #expect(overlay.selectedRegisterIDsInVisibleOrder == [ids[2], ids[3], ids[4]])
        #expect(overlay.selectedRegisterID == ids[4])

        overlay.toggleSelection(registerID: ids[1])
        #expect(overlay.selectedRegisterID == ids[1])
        overlay.extendSelection(to: ids[3])
        #expect(overlay.selectedRegisterIDsInVisibleOrder == [ids[1], ids[2], ids[3]])
        #expect(overlay.selectedRegisterID == ids[3])
    }

    @Test func controllerShiftArrowsExtendAndShrinkThenPlainArrowsCollapse() async throws {
        let (store, ids) = try makeStore(texts: ["A", "B", "C", "D", "E"])
        let overlay = makeOverlay(store: store)
        await overlay.presentForTesting()
        let controller = makeController(store: overlay)

        let shiftRight = try keyEvent(keyCode: 124, modifiers: [.shift])
        #expect(controller.handleLocalKeyDown(shiftRight) == nil)
        #expect(overlay.selectedRegisterIDsInVisibleOrder == [ids[0], ids[1]])
        #expect(overlay.selectedRegisterID == ids[1])

        #expect(controller.handleLocalKeyDown(shiftRight) == nil)
        #expect(overlay.selectedRegisterIDsInVisibleOrder == [ids[0], ids[1], ids[2]])
        #expect(overlay.selectedRegisterID == ids[2])

        let shiftLeft = try keyEvent(keyCode: 123, modifiers: [.shift])
        #expect(controller.handleLocalKeyDown(shiftLeft) == nil)
        #expect(overlay.selectedRegisterIDsInVisibleOrder == [ids[0], ids[1]])
        #expect(overlay.selectedRegisterID == ids[1])

        let right = try keyEvent(keyCode: 124)
        #expect(controller.handleLocalKeyDown(right) == nil)
        #expect(overlay.selectedRegisterIDsInVisibleOrder == [ids[2]])
        #expect(overlay.selectedRegisterID == ids[2])

        let left = try keyEvent(keyCode: 123)
        #expect(controller.handleLocalKeyDown(left) == nil)
        #expect(overlay.selectedRegisterIDsInVisibleOrder == [ids[1]])
        #expect(overlay.selectedRegisterID == ids[1])
    }

    @Test func enterQuickPasteAndPlainClickCommitSingleTargetWithMultiSelection() async throws {
        let (store, ids) = try makeStore(texts: ["A", "B", "C", "D"])
        var committed: [UUID] = []
        let overlay = makeOverlay(store: store) { committed.append($0.id) }
        await overlay.presentForTesting()
        let controller = makeController(store: overlay)

        overlay.extendSelection(to: ids[2])
        #expect(overlay.selectedRegisterIDs.count == 3)

        let enter = try keyEvent(keyCode: 36, characters: "\r")
        #expect(controller.handleLocalKeyDown(enter) == nil)
        await overlay.waitForPendingRegisterAction()
        #expect(committed == [ids[2]])

        #expect(await overlay.quickPasteLazily(slot: 1)?.id == ids[0])
        #expect(committed == [ids[2], ids[0]])

        overlay.commit(registerID: ids[1])
        await overlay.waitForPendingRegisterAction()
        #expect(committed == [ids[2], ids[0], ids[1]])

        #expect(RegisterCardTapAction.action(for: []) == .select)
        #expect(RegisterCardTapAction.action(for: [.command]) == .toggleSelection)
        #expect(RegisterCardTapAction.action(for: [.shift]) == .extendSelection)
        #expect(RegisterCardTapAction.action(for: [.option]) == nil)
        #expect(RegisterCardTapAction.action(for: [.control]) == nil)
        #expect(
            RegisterCardTapAction.action(for: [.command, .shift]) == .toggleSelection
        )
        #expect(RegisterCardTapAction.doubleClickCommits(for: []))
        #expect(!RegisterCardTapAction.doubleClickCommits(for: [.command]))
        #expect(!RegisterCardTapAction.doubleClickCommits(for: [.shift]))
        #expect(!RegisterCardTapAction.doubleClickCommits(for: [.option]))
        #expect(!RegisterCardTapAction.doubleClickCommits(for: [.control]))
        #expect(!RegisterCardTapAction.doubleClickCommits(for: [.command, .shift]))
    }

    @Test func plainClickSelectsOnlyClickedCardWithoutScrolling() async throws {
        let (store, ids) = try makeStore(texts: ["A", "B", "C", "D"])
        var committed: [UUID] = []
        let overlay = makeOverlay(store: store) { committed.append($0.id) }
        await overlay.presentForTesting()

        overlay.extendSelection(to: ids[2])
        #expect(overlay.selectedRegisterIDsInVisibleOrder == [ids[0], ids[1], ids[2]])
        #expect(overlay.selectedRegisterID == ids[2])
        let scrollToken = overlay.selectionFocusScrollToken

        overlay.selectByClick(registerID: ids[1])
        #expect(overlay.selectedRegisterIDs == [ids[1]])
        #expect(overlay.selectedRegisterID == ids[1])
        #expect(overlay.selectionFocusScrollToken == scrollToken)
        #expect(committed.isEmpty)

        overlay.selectByClick(registerID: ids[3])
        #expect(overlay.selectedRegisterIDs == [ids[3]])
        #expect(overlay.selectedRegisterID == ids[3])
        #expect(overlay.selectionFocusScrollToken == scrollToken)
        #expect(committed.isEmpty)

        overlay.selectNext()
        #expect(overlay.selectedRegisterID == ids[3])
        overlay.selectPrevious()
        #expect(overlay.selectedRegisterID == ids[2])
        #expect(overlay.selectionFocusScrollToken > scrollToken)
        #expect(committed.isEmpty)
    }

    @Test func missingFileCommitShowsNoticeForEnterAndCardCommit() async throws {
        let id = UUID()
        let register = RegisterSnapshot(
            id: id,
            registerBinID: historyID,
            kind: .text,
            text: "Gone",
            isSyncEligible: true,
            captureTime: base,
            entryTime: base,
            updatedAt: base
        )
        let missing = [MissingFileReference(index: 0, displayName: "gone.txt")]
        let loaded = RegisterCardPresentationBuilder.make(
            register: register,
            missingReferences: missing
        )
        let loader = FakeRegisterLoader(
            active: [RegisterSummary(id: id)],
            loaded: [id: loaded],
            healthResults: [id: false]
        )
        var committed: [UUID] = []
        var notices: [ToastSpec] = []
        let overlay = OverlayStore(loader: loader) { committed.append($0.id) }
        overlay.onNotice = { notices.append($0) }
        await overlay.presentForTesting()
        #expect(overlay.missingReferences(for: id) == missing)

        overlay.commitSelected()
        await overlay.waitForPendingRegisterAction()
        #expect(committed.isEmpty)
        #expect(notices == [.notice(message: "Locate missing files before copying")])

        notices.removeAll()
        overlay.commit(registerID: id)
        await overlay.waitForPendingRegisterAction()
        #expect(committed.isEmpty)
        #expect(notices == [.notice(message: "Locate missing files before copying")])
    }

    @Test func cancelledMissingFileCommitDoesNotShowNotice() async throws {
        let id = UUID()
        let register = RegisterSnapshot(
            id: id,
            registerBinID: historyID,
            kind: .text,
            text: "Gone",
            isSyncEligible: true,
            captureTime: base,
            entryTime: base,
            updatedAt: base
        )
        let missing = [MissingFileReference(index: 0, displayName: "gone.txt")]
        let loaded = RegisterCardPresentationBuilder.make(
            register: register,
            missingReferences: missing
        )
        let gate = RegisterLoadGate()
        let loader = FakeRegisterLoader(
            active: [RegisterSummary(id: id)],
            loaded: [id: loaded],
            healthResults: [id: false],
            healthGates: [id: gate]
        )
        var notices: [ToastSpec] = []
        let overlay = OverlayStore(loader: loader)
        overlay.onNotice = { notices.append($0) }
        await overlay.presentForTesting()

        overlay.commitSelected()
        await gate.waitUntilHeld()
        let pending = overlay.pendingRegisterActionTask
        overlay.markDismissed()
        await gate.release()
        await pending?.value

        #expect(notices.isEmpty)
        #expect(!overlay.isPresented)
    }

    @Test func cardAccessibilityExposesSelectedAndFocusedState() {
        #expect(
            RegisterCardAccessibilityState(isSelected: false, isFocused: false).value
                == ""
        )
        #expect(
            RegisterCardAccessibilityState(isSelected: true, isFocused: false).value
                == "Selected"
        )
        #expect(
            RegisterCardAccessibilityState(isSelected: true, isFocused: true).value
                == "Focused"
        )
    }

    @Test func reloadPreservesExistingSelectedIDsAndDoesNotAutoSelectNewCapture() async throws {
        let (store, ids) = try makeStore(texts: ["A", "B", "C", "D"])
        let overlay = makeOverlay(store: store)
        await overlay.presentForTesting()

        overlay.extendSelection(to: ids[2])
        #expect(overlay.selectedRegisterIDsInVisibleOrder == [ids[0], ids[1], ids[2]])
        #expect(overlay.selectedRegisterID == ids[2])

        let newID = UUID()
        let newerTime = base.addingTimeInterval(100)
        try store.saveRegister(
            RegisterSnapshot(
                id: newID,
                registerBinID: historyID,
                kind: .text,
                text: "New capture",
                isSyncEligible: true,
                captureTime: newerTime,
                entryTime: newerTime,
                updatedAt: newerTime
            )
        )
        await overlay.reloadRegistersForTesting()
        #expect(overlay.visibleRegisters.first?.id == newID)
        #expect(overlay.selectedRegisterIDs == [ids[0], ids[1], ids[2]])
        #expect(overlay.selectedRegisterIDsInVisibleOrder == [ids[0], ids[1], ids[2]])
        #expect(overlay.selectedRegisterID == ids[2])
        #expect(!overlay.isRegisterSelected(newID))

        try store.deleteRegister(id: ids[0])
        await overlay.reloadRegistersForTesting()
        #expect(overlay.selectedRegisterIDs == [ids[1], ids[2]])
        #expect(overlay.selectedRegisterID == ids[2])
        #expect(!overlay.isRegisterSelected(ids[0]))
    }

    @Test func reloadWhileFilteredReconcilesDeletedFocusToNeighborAndKeepsOtherSelected() async throws {
        let (store, ids) = try makeStore(
            texts: ["Match A", "Match B", "Match C", "Other D", "Other E"]
        )
        let overlay = makeOverlay(store: store)
        await overlay.presentForTesting()
        await overlay.updateSearchForTesting("match")
        #expect(overlay.visibleRegisters.map(\.id) == [ids[0], ids[1], ids[2]])

        overlay.extendSelection(to: ids[2])
        #expect(overlay.selectedRegisterIDs == [ids[0], ids[1], ids[2]])
        #expect(overlay.selectedRegisterID == ids[2])

        try store.deleteRegister(id: ids[2])
        await overlay.reloadRegistersForTesting()
        #expect(overlay.visibleRegisters.map(\.id) == [ids[0], ids[1]])
        #expect(overlay.selectedRegisterIDs == [ids[0], ids[1], ids[3]])
        #expect(overlay.selectedRegisterID == ids[3])
        #expect(!overlay.isRegisterSelected(ids[2]))
    }

    @Test func searchChangesAndCollapseResetMultiSelectionToFocusedRegister() async throws {
        let (store, ids) = try makeStore(
            texts: ["Match A", "Match B", "Match C", "Other D"]
        )
        let overlay = makeOverlay(store: store)
        await overlay.presentForTesting()

        overlay.extendSelection(to: ids[2])
        #expect(overlay.selectedRegisterIDs.count == 3)
        await overlay.updateSearchForTesting("match a")
        #expect(overlay.selectedRegisterIDs == [ids[0]])
        #expect(overlay.selectedRegisterID == ids[0])
        #expect(overlay.selectedRegister?.id == ids[0])

        await overlay.updateSearchForTesting("")
        #expect(overlay.selectedRegisterIDs == [ids[0]])
        #expect(overlay.selectedRegister?.id == ids[0])

        overlay.extendSelection(to: ids[1])
        #expect(overlay.selectedRegisterIDs.count == 2)
        overlay.toggleSearch()
        await overlay.collapseSearchForTesting()
        #expect(overlay.selectedRegisterIDs == [ids[1]])
        #expect(overlay.selectedRegisterID == ids[1])
    }

    @Test func dismissRegisterBinSwitchAndEmptyResultsResetSelection() async throws {
        let (store, ids) = try makeStore(texts: ["A", "B", "C"])
        let custom = try store.createRegisterBin(
            name: "Custom",
            color: .blue,
            at: base.addingTimeInterval(50)
        )
        let customTime = base.addingTimeInterval(60)
        let customRegister = RegisterSnapshot(
            id: UUID(),
            registerBinID: custom.id,
            kind: .text,
            text: "Custom one",
            isSyncEligible: true,
            captureTime: customTime,
            entryTime: customTime,
            updatedAt: customTime
        )
        try store.saveRegister(customRegister)
        let overlay = makeOverlay(store: store)
        await overlay.presentForTesting()

        overlay.extendSelection(to: ids[2])
        #expect(overlay.selectedRegisterIDs.count == 3)
        overlay.markDismissed()
        #expect(overlay.selectedRegisterIDs.isEmpty)
        #expect(overlay.selectedRegisterID == nil)

        await overlay.presentForTesting()
        overlay.extendSelection(to: ids[2])
        #expect(overlay.selectedRegisterIDs.count == 3)
        await overlay.selectRegisterBinForTesting(id: custom.id)
        #expect(overlay.selectedRegisterIDs == [customRegister.id])
        #expect(overlay.selectedRegisterID == customRegister.id)

        overlay.selectRegisterBin(id: historyID)
        await overlay.loadVisibleRegistersForTesting()
        overlay.extendSelection(to: ids[2])
        await overlay.updateSearchForTesting("missing")
        #expect(overlay.visibleRegisters.isEmpty)
        #expect(overlay.selectedRegisterIDs.isEmpty)
        #expect(overlay.selectedRegisterID == nil)
        #expect(overlay.selectedRegister == nil)
        #expect(overlay.emptyState == .noSearchResults)
    }

    @Test func contextMenuTargetSelectionPreservesSelectedAndSelectsOnlyUnselected() async throws {
        let a = UUID()
        let b = UUID()
        let c = UUID()
        let visible = [a, b, c]
        var selection = RegisterSelection()
        selection.selectOnly(a)
        selection.toggle(c, visibleIDs: visible)

        let preserved = RegisterCardContextMenuTarget.resolve(
            registerID: c,
            selection: selection,
            visibleIDs: visible
        )
        #expect(preserved.selection == selection)
        #expect(preserved.orderedRegisterIDs == [a, c])
        #expect(preserved.isBulk)

        let refocused = RegisterCardContextMenuTarget.resolve(
            registerID: a,
            selection: selection,
            visibleIDs: visible
        )
        #expect(refocused.selection.selectedIDs == [a, c])
        #expect(refocused.selection.focusedID == a)
        #expect(refocused.orderedRegisterIDs == [a, c])
        #expect(refocused.isBulk)

        let retargeted = RegisterCardContextMenuTarget.resolve(
            registerID: b,
            selection: selection,
            visibleIDs: visible
        )
        #expect(retargeted.selection.selectedIDs == [b])
        #expect(retargeted.selection.focusedID == b)
        #expect(retargeted.orderedRegisterIDs == [b])
        #expect(!retargeted.isBulk)

        let (store, ids) = try makeStore(texts: ["A", "B", "C", "D", "E"])
        let overlay = makeOverlay(store: store)
        await overlay.presentForTesting()
        overlay.toggleSelection(registerID: ids[2])
        overlay.toggleSelection(registerID: ids[4])
        #expect(overlay.selectedRegisterIDsInVisibleOrder == [ids[0], ids[2], ids[4]])
        #expect(overlay.selectedRegisterID == ids[4])

        let preservedInOverlay = overlay.prepareContextMenu(for: ids[2])
        #expect(preservedInOverlay.isBulk)
        #expect(preservedInOverlay.orderedRegisterIDs == [ids[0], ids[2], ids[4]])
        #expect(overlay.selectedRegisterIDsInVisibleOrder == [ids[0], ids[2], ids[4]])
        #expect(overlay.selectedRegisterID == ids[2])

        let retargetedInOverlay = overlay.prepareContextMenu(for: ids[1])
        #expect(!retargetedInOverlay.isBulk)
        #expect(retargetedInOverlay.orderedRegisterIDs == [ids[1]])
        #expect(overlay.selectedRegisterIDs == [ids[1]])
        #expect(overlay.selectedRegisterID == ids[1])
    }

    @Test func dragPayloadUsesVisibleSelectionOrderOrSingleUnselectedCard() async throws {
        let a = UUID()
        let b = UUID()
        let c = UUID()
        let d = UUID()
        #expect(
            PutDragPayload.registerDrag(registerID: b, selectedRegisterIDs: [a, b, c])
                == .registers([a, b, c])
        )
        #expect(
            PutDragPayload.registerDrag(registerID: d, selectedRegisterIDs: [a, b, c])
                == .register(d)
        )
        #expect(
            PutDragPayload.registerDrag(registerID: a, selectedRegisterIDs: [a])
                == .registers([a])
        )
        #expect(
            PutDragPayload.registerDrag(registerID: a, selectedRegisterIDs: [])
                == .register(a)
        )

        let (store, ids) = try makeStore(texts: ["A", "B", "C", "D", "E"])
        let overlay = makeOverlay(store: store)
        await overlay.presentForTesting()
        overlay.toggleSelection(registerID: ids[4])
        overlay.toggleSelection(registerID: ids[2])
        #expect(overlay.selectedRegisterIDsInVisibleOrder == [ids[0], ids[2], ids[4]])

        let selectedPayload = PutDragPayload.registerDrag(
            registerID: ids[2],
            selectedRegisterIDs: overlay.selectedRegisterIDsInVisibleOrder
        )
        #expect(selectedPayload == .registers([ids[0], ids[2], ids[4]]))

        let unselectedPayload = PutDragPayload.registerDrag(
            registerID: ids[1],
            selectedRegisterIDs: overlay.selectedRegisterIDsInVisibleOrder
        )
        #expect(unselectedPayload == .register(ids[1]))

        let draggedSelected = try #require(
            overlay.visibleRegisters.first(where: { $0.id == ids[2] })
        )
        #expect(
            overlay.dragPayload(for: draggedSelected).internalPayload
                == .registers([ids[0], ids[2], ids[4]])
        )
        let draggedUnselected = try #require(
            overlay.visibleRegisters.first(where: { $0.id == ids[1] })
        )
        #expect(
            overlay.dragPayload(for: draggedUnselected).internalPayload
                == .register(ids[1])
        )

        overlay.setSelectedRegisterID(ids[3])
        #expect(
            PutDragPayload.registerDrag(
                registerID: ids[3],
                selectedRegisterIDs: overlay.selectedRegisterIDsInVisibleOrder
            ) == .registers([ids[3]])
        )
        let singleSelected = try #require(
            overlay.visibleRegisters.first(where: { $0.id == ids[3] })
        )
        #expect(
            overlay.dragPayload(for: singleSelected).internalPayload
                == .registers([ids[3]])
        )
    }

    @Test func bulkMoveThroughOverlayMovesGroupPreservesOrderAndReconcilesSelection() async throws {
        let (store, ids) = try makeStore(texts: ["A", "B", "C", "D", "E"])
        let custom = try store.createRegisterBin(
            name: "Custom",
            color: .green,
            at: base.addingTimeInterval(10)
        )
        let existing = RegisterSnapshot(
            id: UUID(),
            registerBinID: custom.id,
            kind: .text,
            text: "Existing",
            isSyncEligible: true,
            captureTime: base.addingTimeInterval(11),
            entryTime: base.addingTimeInterval(11),
            updatedAt: base.addingTimeInterval(11)
        )
        try store.saveRegister(existing)
        let before = try store.registers()
        let captures = Dictionary(uniqueKeysWithValues: before.map { ($0.id, $0.captureTime) })
        let overlay = makeOverlay(store: store)
        await overlay.presentForTesting()
        overlay.toggleSelection(registerID: ids[2])
        overlay.toggleSelection(registerID: ids[4])
        #expect(overlay.selectedRegisterIDsInVisibleOrder == [ids[0], ids[2], ids[4]])
        let moveTime = base.addingTimeInterval(100)

        var reads: [Int] = []
        store.registerFetchObserver = { _, count in reads.append(count) }
        try overlay.moveSelectedRegisters(to: custom.id, at: moveTime)
        store.registerFetchObserver = nil
        #expect(reads == [3])
        await overlay.loadVisibleRegistersForTesting()

        let destination = try store.registers(onRegisterBin: custom.id)
        #expect(destination.map(\.id) == [ids[0], ids[2], ids[4], existing.id])
        for register in destination.prefix(3) {
            #expect(register.captureTime == captures[register.id]!)
            #expect(register.registerBinID == custom.id)
        }
        #expect(destination[0].entryTime == moveTime)
        #expect(destination[0].entryTime! > destination[1].entryTime!)
        #expect(destination[1].entryTime! > destination[2].entryTime!)
        #expect(destination[2].entryTime! > existing.entryTime!)
        #expect(try store.clipboardHistoryRegisters().map(\.id) == [ids[1], ids[3]])
        #expect(overlay.visibleRegisters.map(\.id) == [ids[1], ids[3]])
        #expect(overlay.selectedRegisterIDs == [ids[1]])
        #expect(overlay.selectedRegisterID == ids[1])

        let missingDestination = UUID()
        #expect(
            throws: RegisterBinAccessError.inaccessibleRegisterBin(missingDestination)
        ) {
            try overlay.moveSelectedRegisters(
                to: missingDestination,
                at: base.addingTimeInterval(200)
            )
        }
        #expect(try store.clipboardHistoryRegisters().map(\.id) == [ids[1], ids[3]])
        #expect(overlay.selectedRegisterID == ids[1])
        #expect(overlay.selectedRegisterIDs == [ids[1]])
    }

    @Test func commitDismissalClearsMultiSelectionAndLeavesFocusedTargetOnly() async throws {
        let (store, ids) = try makeStore(texts: ["A", "B", "C"])
        var committed: [UUID] = []
        let overlay = makeOverlay(store: store) { committed.append($0.id) }
        await overlay.presentForTesting()
        let controller = makeController(store: overlay)
        overlay.onCommit = { snapshot in
            committed.append(snapshot.id)
            _ = controller.commit(snapshot)
        }
        overlay.extendSelection(to: ids[2])
        #expect(overlay.selectedRegisterIDs.count == 3)

        let enter = try keyEvent(keyCode: 36, characters: "\r")
        #expect(controller.handleLocalKeyDown(enter) == nil)
        await overlay.waitForPendingRegisterAction()
        await controller.waitForPendingCommit()

        #expect(committed == [ids[2]])
        #expect(!overlay.isPresented)
        #expect(overlay.selectedRegisterIDs.isEmpty)
        #expect(overlay.selectedRegisterID == nil)
    }

    @Test func movingSelectionToCurrentRegisterBinIsNoOpAndPreservesSelection() async throws {
        let (store, ids) = try makeStore(texts: ["A", "B", "C"])
        let overlay = makeOverlay(store: store)
        await overlay.presentForTesting()
        overlay.extendSelection(to: ids[2])
        let before = try store.registers()

        try overlay.moveSelectedRegisters(to: historyID, at: base.addingTimeInterval(50))

        #expect(try store.registers() == before)
        #expect(overlay.selectedRegisterIDsInVisibleOrder == [ids[0], ids[1], ids[2]])
        #expect(overlay.selectedRegisterID == ids[2])
        #expect(overlay.visibleRegisters.map(\.id) == ids)
    }

    @Test func bulkDeleteThroughOverlayDeletesSelectionAndReconcilesNeighborFallback() async throws {
        let (store, ids) = try makeStore(texts: ["A", "B", "C", "D", "E"])
        let overlay = makeOverlay(store: store)
        await overlay.presentForTesting()
        overlay.extendSelection(to: ids[2])
        #expect(overlay.selectedRegisterIDsInVisibleOrder == [ids[0], ids[1], ids[2]])
        #expect(overlay.selectedRegisterID == ids[2])

        var reads: [Int] = []
        store.registerFetchObserver = { _, count in reads.append(count) }
        try overlay.deleteSelectedRegisters()
        store.registerFetchObserver = nil
        #expect(reads == [3])
        await overlay.loadVisibleRegistersForTesting()

        #expect(try store.clipboardHistoryRegisters().map(\.id) == [ids[3], ids[4]])
        #expect(overlay.visibleRegisters.map(\.id) == [ids[3], ids[4]])
        #expect(overlay.selectedRegisterIDs == [ids[3]])
        #expect(overlay.selectedRegisterID == ids[3])

        overlay.setSelectedRegisterID(nil)
        try overlay.deleteSelectedRegisters()
        #expect(try store.clipboardHistoryRegisters().map(\.id) == [ids[3], ids[4]])
    }

    @Test func bulkDeleteFailureRollsBackStoreAndSelectionAndRetrySucceeds() async throws {
        let (store, ids) = try makeStore(texts: ["A", "B", "C"])
        let overlay = makeOverlay(store: store)
        await overlay.presentForTesting()
        overlay.extendSelection(to: ids[1])
        #expect(overlay.selectedRegisterIDsInVisibleOrder == [ids[0], ids[1]])
        #expect(overlay.selectedRegisterID == ids[1])
        let registersBefore = try store.registers()
        let persistedBefore = try StorageFixtures.persistedRegisters(of: store)
        store.injectedSaveFailure = BulkDeleteOverlaySaveError.failed

        #expect(throws: BulkDeleteOverlaySaveError.failed) {
            try overlay.deleteSelectedRegisters()
        }

        #expect(store.injectedSaveFailure == nil)
        #expect(try store.registers() == registersBefore)
        #expect(try StorageFixtures.persistedRegisters(of: store) == persistedBefore)
        #expect(overlay.visibleRegisters.map(\.id) == ids)
        #expect(overlay.selectedRegisterIDsInVisibleOrder == [ids[0], ids[1]])
        #expect(overlay.selectedRegisterID == ids[1])

        try overlay.deleteSelectedRegisters()
        await overlay.loadVisibleRegistersForTesting()
        #expect(try store.clipboardHistoryRegisters().map(\.id) == [ids[2]])
        #expect(overlay.visibleRegisters.map(\.id) == [ids[2]])
        #expect(overlay.selectedRegisterIDs == [ids[2]])
        #expect(overlay.selectedRegisterID == ids[2])
    }

    @Test func deleteKeyDeletesWholeSelectionAndReconcilesSelection() async throws {
        let (store, ids) = try makeStore(texts: ["A", "B", "C", "D", "E"])
        let overlay = makeOverlay(store: store)
        await overlay.presentForTesting()
        let controller = makeController(store: overlay)

        overlay.extendSelection(to: ids[1])
        #expect(overlay.selectedRegisterIDsInVisibleOrder == [ids[0], ids[1]])
        let forwardDelete = try keyEvent(keyCode: 117)
        #expect(controller.handleLocalKeyDown(forwardDelete) == nil)
        await overlay.loadVisibleRegistersForTesting()
        #expect(try store.clipboardHistoryRegisters().map(\.id) == [ids[2], ids[3], ids[4]])
        #expect(overlay.selectedRegisterIDs == [ids[2]])
        #expect(overlay.selectedRegisterID == ids[2])

        overlay.extendSelection(to: ids[3])
        #expect(overlay.selectedRegisterIDsInVisibleOrder == [ids[2], ids[3]])
        let backspace = try keyEvent(keyCode: 51, characters: "\u{7F}")
        #expect(controller.handleLocalKeyDown(backspace) == nil)
        await overlay.loadVisibleRegistersForTesting()
        #expect(try store.clipboardHistoryRegisters().map(\.id) == [ids[4]])
        #expect(overlay.selectedRegisterIDs == [ids[4]])
        #expect(overlay.selectedRegisterID == ids[4])
    }

    @Test func emptyRegisterBinSelectionOperationsAreNoOps() async throws {
        let store = try StorageFixtures.makeStore()
        try store.saveRegisterBin(.clipboardHistory(updatedAt: base))
        let overlay = makeOverlay(store: store)
        await overlay.presentForTesting()

        #expect(overlay.selectedRegisterID == nil)
        #expect(overlay.selectedRegisterIDs.isEmpty)
        #expect(overlay.selectedRegisterIDsInVisibleOrder.isEmpty)

        overlay.selectNext()
        overlay.selectPrevious()
        overlay.extendSelection(by: 1)
        overlay.extendSelection(by: -1)
        overlay.extendSelection(to: UUID())
        overlay.toggleSelection(registerID: UUID())
        overlay.collapseSelectionToFocus()
        #expect(overlay.selectedRegisterID == nil)
        #expect(overlay.selectedRegisterIDs.isEmpty)

        await overlay.reloadRegistersForTesting()
        #expect(overlay.selectedRegisterID == nil)
        #expect(overlay.selectedRegisterIDs.isEmpty)
    }
}

private extension RegisterSelection {
    func selectedRegisterIDs(orderedBy orderedIDs: [UUID]) -> [UUID] {
        orderedSelectedIDs(in: orderedIDs)
    }
}


private enum BulkDeleteOverlaySaveError: Error, Equatable {
    case failed
}
