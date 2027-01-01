import AppKit
import Carbon
import QuartzCore
import SwiftUI

/// Owns the RegisterBin overlay panel, placement, keyboard handling, and commit flow.
final class OverlayController: NSObject {
    static let mouseDownEventMask: NSEvent.EventTypeMask = [
        .leftMouseDown, .rightMouseDown, .otherMouseDown,
    ]
    static let continuationLocationTolerance: CGFloat = 6
    static let minimumPendingDismissalLifetime: TimeInterval = 0.5
    static let quickPasteKeyCodes: [UInt16: Int] = [
        UInt16(kVK_ANSI_1): 1,
        UInt16(kVK_ANSI_2): 2,
        UInt16(kVK_ANSI_3): 3,
        UInt16(kVK_ANSI_4): 4,
        UInt16(kVK_ANSI_5): 5,
        UInt16(kVK_ANSI_6): 6,
        UInt16(kVK_ANSI_7): 7,
        UInt16(kVK_ANSI_8): 8,
        UInt16(kVK_ANSI_9): 9,
    ]

    let store: OverlayStore
    let menuController: AppMenuController
    let directPaste: DirectPasteCoordinator
    let accessController: PasteboardAccessController?
    let screenSharingVisibility: ScreenSharingVisibilityController
    let overlayHotKeyRegistrar: (any HotKeyRegistering)?
    var menuTrackingDepth = 0
    var quickPasteHotKeys: QuickPasteHotKeyManager?
    var plainTextModifier: PlainTextModifier {
        didSet {
            store.plainTextModifier = plainTextModifier
            store.updateModifierFlags(modifierFlagsProvider())
        }
    }
    var quickPasteModifier: PlainTextModifier {
        didSet {
            store.quickPasteModifier = quickPasteModifier
            store.updateModifierFlags(modifierFlagsProvider())
            refreshOverlayHotKeys()
        }
    }
    var modifierFlagsProvider: () -> NSEvent.ModifierFlags
    let modifierPoller: ModifierFlagsPoller
    let now: () -> TimeInterval
    var panel: OverlayPanel?
    var globalMouseMonitor: Any?
    var localKeyMonitor: Any?
    var outsideGestureGlobalMonitor: Any?
    var outsideGestureLocalMonitor: Any?
    var pendingOutsideDismissal: OverlayMouseDown?
    let frontmostTarget: () -> PreviousAppTarget?
    private(set) var pendingCommitTask: Task<Void, Never>?

    init(
        store: OverlayStore,
        menuController: AppMenuController,
        commitExecutor: CommitExecutor,
        directPaste: DirectPasteCoordinator? = nil,
        accessController: PasteboardAccessController? = nil,
        screenSharingVisibility: ScreenSharingVisibilityController =
            ScreenSharingVisibilityController(),
        plainTextModifier: PlainTextModifier = .shift,
        quickPasteModifier: PlainTextModifier = .command,
        modifierFlagsProvider: @escaping () -> NSEvent.ModifierFlags = {
            NSEvent.modifierFlags
        },
        quickPasteRegistrar: (any HotKeyRegistering)? = nil,
        now: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime },
        modifierPoller: ModifierFlagsPoller? = nil,
        frontmostTarget: @escaping () -> PreviousAppTarget? = {
            guard let app = NSWorkspace.shared.frontmostApplication,
                app.processIdentifier != ProcessInfo.processInfo.processIdentifier,
                app.activationPolicy == .regular, !app.isTerminated
            else { return nil }
            return PreviousAppTarget(RunningApplicationPreviousApp(app))
        }
    ) {
        self.overlayHotKeyRegistrar = quickPasteRegistrar
        self.store = store
        self.menuController = menuController
        self.directPaste =
            directPaste ?? DirectPasteCoordinator.clipboardOnly(executor: commitExecutor)
        self.accessController = accessController
        self.screenSharingVisibility = screenSharingVisibility
        self.plainTextModifier = plainTextModifier
        self.quickPasteModifier = quickPasteModifier
        self.modifierFlagsProvider = modifierFlagsProvider
        self.modifierPoller = modifierPoller ?? ModifierFlagsPoller()
        self.now = now
        self.frontmostTarget = frontmostTarget
        super.init()
        store.plainTextModifier = plainTextModifier
        store.quickPasteModifier = quickPasteModifier
        if let quickPasteRegistrar {
            quickPasteHotKeys = QuickPasteHotKeyManager(
                registrar: quickPasteRegistrar
            ) { [weak self] slot in
                self?.handleQuickPaste(slot: slot)
            }
        }
    }

    var isOpen: Bool {
        panel?.isVisible == true
    }

    func toggle() {
        if isOpen {
            dismiss()
        } else {
            present()
        }
    }

    func handleReopen() {
        toggleFromUserGesture()
    }

    func handleStatusItemClick() {
        toggleFromUserGesture()
    }

    private func toggleFromUserGesture() {
        if consumePendingOutsideDismissal() { return }
        toggle()
    }

    func showNextRegisterBin() {
        guard acceptsOverlayShortcuts, !store.isAuthenticatingRegisterBin else { return }
        if !isOpen {
            present()
        }
        store.showNextRegisterBin()
    }

    func showPreviousRegisterBin() {
        guard acceptsOverlayShortcuts, !store.isAuthenticatingRegisterBin else { return }
        if !isOpen {
            present()
        }
        store.showPreviousRegisterBin()
    }

    func present(preferClipboardHistory: Bool = false) {
        directPaste.cancelPendingCommit()
        clearOutsideInteraction()
        accessController?.refresh()
        store.markPresented(preferClipboardHistory: preferClipboardHistory)
        store.updateModifierFlags(modifierFlagsProvider())

        let screen = ActiveScreen.containingMouse()
        let targetFrame = OverlayLayout.frame(forScreenFrame: screen.frame)
        let panel = panel ?? makePanel()
        self.panel = panel

        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let startFrame =
            reduceMotion
            ? targetFrame
            : targetFrame.offsetBy(dx: 0, dy: -OverlayLayout.slideDistance)
        panel.setFrame(startFrame, display: false)
        panel.alphaValue = 0
        panel.makeKeyAndOrderFront(nil)
        refreshOverlayHotKeys()

        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.18
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().alphaValue = 1
            if !reduceMotion {
                panel.animator().setFrame(targetFrame, display: true)
            }
        }
        installDismissMonitors()
        startModifierPolling()
    }

    func dismiss() {
        clearOutsideInteraction()
        hidePanel()
    }

    func hidePanel() {
        directPaste.cancelPendingCommit()
        hidePanelContent()
    }

    private func hidePanelContent() {
        stopModifierPolling()
        overlayHotKeyRegistrar?.unregister(id: GlobalHotKeyID.dismissOverlay)
        quickPasteHotKeys?.overlayDidClose()
        removeDismissMonitors()
        panel?.orderOut(nil)
        store.markDismissed()
    }

    private func completeCommitDismissal() {
        clearOutsideInteraction()
        hidePanelContent()
    }

    func handleEscape() {
        if store.isPreviewPresented {
            store.dismissPreview()
            return
        }
        if store.isEditingRegisterBinName {
            store.cancelRename()
            return
        }
        if store.isSuggestionListPresented {
            store.dismissSuggestionList()
            return
        }
        if store.isFilterPopoverPresented {
            store.dismissFilterPopover()
            return
        }
        if store.isSearchExpanded || !store.searchQuery.isEmpty {
            store.collapseSearch()
            return
        }
        dismiss()
    }

    func handleQuickPaste(slot: Int) {
        guard store.isPresented, acceptsOverlayShortcuts, !store.isAuthenticatingRegisterBin else {
            return
        }
        let flags = modifierFlagsProvider()
        store.updateModifierFlags(flags)
        store.quickPaste(slot: slot)
    }

    @discardableResult
    func commit(
        _ register: RegisterSnapshot,
        canCommitValidated: Bool = false,
        allowDirectPaste: Bool = true
    ) -> Task<Void, Never>? {
        if !canCommitValidated {
            guard store.canCommit(register) else { return nil }
        }
        let flags = modifierFlagsProvider()
        store.updateModifierFlags(flags)
        let plainTextOnly = store.alwaysPastePlainText || plainTextModifier.isHeld(in: flags)
        // Resolve at commit so a keyboard app switch changes the destination.
        let previousApp = store.isAuthenticatingRegisterBin ? nil : frontmostTarget()
        let task = directPaste.commit(
            register,
            plainTextOnly: plainTextOnly,
            fileReferences: store.fileReferences?.commitFileResolver,
            previousApp: previousApp,
            beforeCompletion: { [weak self] in
                self?.completeCommitDismissal()
                self?.store.recordCommit(registerID: register.id)
            },
            backgroundCapturePaused: accessController?.isBackgroundCapturePaused ?? false,
            allowDirectPaste: allowDirectPaste
        )
        pendingCommitTask = task
        return task
    }

    /// Test seam: waits for the most recently started commit action.
    func waitForPendingCommit() async {
        await pendingCommitTask?.value
    }

    private func makePanel() -> OverlayPanel {
        let panel = OverlayPanel.makeOverlayPanel()
        screenSharingVisibility.register(panel)
        panel.onEscape = { [weak self] in self?.handleEscape() }
        panel.contentView = NSHostingView(
            rootView: OverlayRootView(
                store: store,
                accessController: accessController,
                onShowMenu: { [weak self] in
                    guard let self else { return }
                    self.menuController.popUp(atScreenPoint: NSEvent.mouseLocation)
                }
            )
        )
        return panel
    }
}
