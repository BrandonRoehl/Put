import AppKit
import Carbon
import QuartzCore
import SwiftUI

struct OverlayMouseDown: Equatable, Sendable {
    let timestamp: TimeInterval
    let location: CGPoint

    init(timestamp: TimeInterval, location: CGPoint) {
        self.timestamp = timestamp
        self.location = location
    }

    init(_ event: NSEvent) {
        self.timestamp = event.timestamp
        if let window = event.window {
            self.location = window.convertPoint(toScreen: event.locationInWindow)
        } else {
            self.location = event.locationInWindow
        }
    }
}

/// Owns the Putboard overlay panel, placement, keyboard handling, and commit flow.
final class OverlayController: NSObject {
    private static let mouseDownEventMask: NSEvent.EventTypeMask = [
        .leftMouseDown, .rightMouseDown, .otherMouseDown,
    ]
    private static let continuationLocationTolerance: CGFloat = 6
    private static let minimumPendingDismissalLifetime: TimeInterval = 0.5
    private static let quickPasteKeyCodes: [UInt16: Int] = [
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

    private let store: OverlayStore
    private let menuController: AppMenuController
    private let directPaste: DirectPasteCoordinator
    private let accessController: PasteboardAccessController?
    private var quickPasteHotKeys: QuickPasteHotKeyManager?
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
            quickPasteHotKeys?.modifierDidChange(to: quickPasteModifier, isOpen: isOpen)
        }
    }
    var modifierFlagsProvider: () -> NSEvent.ModifierFlags
    private let now: () -> TimeInterval
    private var panel: OverlayPanel?
    private var globalMouseMonitor: Any?
    private var localKeyMonitor: Any?
    private var outsideGestureGlobalMonitor: Any?
    private var outsideGestureLocalMonitor: Any?
    private var pendingOutsideDismissal: OverlayMouseDown?
    private var observesAppActivation = false
    private var previousApplication: NSRunningApplication?

    init(
        store: OverlayStore,
        menuController: AppMenuController,
        commitExecutor: CommitExecutor,
        directPaste: DirectPasteCoordinator? = nil,
        accessController: PasteboardAccessController? = nil,
        plainTextModifier: PlainTextModifier = .shift,
        quickPasteModifier: PlainTextModifier = .command,
        modifierFlagsProvider: @escaping () -> NSEvent.ModifierFlags = {
            NSEvent.modifierFlags
        },
        quickPasteRegistrar: (any HotKeyRegistering)? = nil,
        now: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }
    ) {
        self.store = store
        self.menuController = menuController
        self.directPaste =
            directPaste ?? DirectPasteCoordinator.clipboardOnly(executor: commitExecutor)
        self.accessController = accessController
        self.plainTextModifier = plainTextModifier
        self.quickPasteModifier = quickPasteModifier
        self.modifierFlagsProvider = modifierFlagsProvider
        self.now = now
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

    /// Handles mouse-down events outside the overlay panel, including clicks in
    /// Put's own windows while the global monitor does not see them.
    func handleOutsideMouseDown(_ mouseDown: OverlayMouseDown) {
        if isOpen {
            hidePanel()
            pendingOutsideDismissal = mouseDown
            installOutsideGestureMonitors()
            return
        }
        guard let pendingOutsideDismissal else { return }
        if isContinuation(of: pendingOutsideDismissal, mouseDown) {
            self.pendingOutsideDismissal = mouseDown
        } else {
            clearOutsideInteraction()
        }
    }

    func showNextPutboard() {
        if !isOpen {
            present()
        }
        store.showNextPutboard()
    }

    func showPreviousPutboard() {
        if !isOpen {
            present()
        }
        store.showPreviousPutboard()
    }

    func present(preferClipboardHistory: Bool = false) {
        clearOutsideInteraction()
        if let frontmost = NSWorkspace.shared.frontmostApplication,
            frontmost.processIdentifier != ProcessInfo.processInfo.processIdentifier
        {
            previousApplication = frontmost
        }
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
        quickPasteHotKeys?.overlayDidOpen(modifier: quickPasteModifier)

        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.18
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().alphaValue = 1
            if !reduceMotion {
                panel.animator().setFrame(targetFrame, display: true)
            }
        }
        installDismissMonitors()
    }

    func dismiss() {
        clearOutsideInteraction()
        hidePanel()
    }

    private func hidePanel() {
        quickPasteHotKeys?.overlayDidClose()
        removeDismissMonitors()
        panel?.orderOut(nil)
        store.markDismissed()
    }

    private func consumePendingOutsideDismissal() -> Bool {
        guard let pendingOutsideDismissal else { return false }
        let lifetime = max(
            NSEvent.doubleClickInterval,
            Self.minimumPendingDismissalLifetime
        )
        guard now() - pendingOutsideDismissal.timestamp <= lifetime else {
            clearOutsideInteraction()
            return false
        }
        clearOutsideInteraction()
        return true
    }

    private func isContinuation(
        of previous: OverlayMouseDown,
        _ next: OverlayMouseDown
    ) -> Bool {
        guard next.timestamp >= previous.timestamp,
            next.timestamp - previous.timestamp <= NSEvent.doubleClickInterval
        else {
            return false
        }
        let distance = hypot(
            next.location.x - previous.location.x,
            next.location.y - previous.location.y
        )
        return distance <= Self.continuationLocationTolerance
    }

    private func installOutsideGestureMonitors() {
        removeOutsideGestureMonitors()
        outsideGestureGlobalMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: Self.mouseDownEventMask
        ) { [weak self] event in
            let mouseDown = OverlayMouseDown(event)
            Self.onMainThread { [weak self] in
                self?.handleOutsideMouseDown(mouseDown)
            }
        }
        outsideGestureLocalMonitor = NSEvent.addLocalMonitorForEvents(
            matching: Self.mouseDownEventMask
        ) { [weak self] event in
            self?.handleOutsideMouseDown(OverlayMouseDown(event))
            return event
        }
    }

    private func removeOutsideGestureMonitors() {
        if let outsideGestureGlobalMonitor {
            NSEvent.removeMonitor(outsideGestureGlobalMonitor)
            self.outsideGestureGlobalMonitor = nil
        }
        if let outsideGestureLocalMonitor {
            NSEvent.removeMonitor(outsideGestureLocalMonitor)
            self.outsideGestureLocalMonitor = nil
        }
    }

    private func clearOutsideInteraction() {
        pendingOutsideDismissal = nil
        removeOutsideGestureMonitors()
    }

    private nonisolated static func onMainThread(_ body: @escaping @MainActor () -> Void) {
        if Thread.isMainThread {
            MainActor.assumeIsolated(body)
        } else {
            Task { @MainActor in
                body()
            }
        }
    }

    func handleEscape() {
        if store.isEditingPutboardName {
            store.cancelRename()
            return
        }
        if store.clearSearchQueryForEscape() {
            return
        }
        dismiss()
    }

    func handleQuickPaste(slot: Int) {
        guard store.isPresented else { return }
        let flags = modifierFlagsProvider()
        store.updateModifierFlags(flags)
        store.quickPaste(slot: slot)
    }

    func commit(_ register: RegisterSnapshot) {
        guard store.canCommit(register) else { return }
        let flags = modifierFlagsProvider()
        store.updateModifierFlags(flags)
        let plainTextOnly = store.alwaysPastePlainText || plainTextModifier.isHeld(in: flags)
        let previousApp = previousApplication.map { application in
            PreviousAppTarget(RunningApplicationPreviousApp(application))
        }
        directPaste.commit(
            register,
            plainTextOnly: plainTextOnly,
            fileReferences: store.fileReferences,
            previousApp: previousApp,
            beforeCompletion: { [weak self] in
                self?.dismiss()
            },
            backgroundCapturePaused: accessController?.isBackgroundCapturePaused ?? false
        )
    }

    private func makePanel() -> OverlayPanel {
        let panel = OverlayPanel.makeOverlayPanel()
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

    private func installDismissMonitors() {
        removeDismissMonitors()
        globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: Self.mouseDownEventMask
        ) { [weak self] event in
            let mouseDown = OverlayMouseDown(event)
            Self.onMainThread { [weak self] in
                self?.handleOutsideMouseDown(mouseDown)
            }
        }
        localKeyMonitor = NSEvent.addLocalMonitorForEvents(
            matching: [
                .keyDown, .keyUp, .flagsChanged, .leftMouseDown, .rightMouseDown, .otherMouseDown,
            ]
        ) { [weak self] event in
            guard let self else { return event }
            switch event.type {
            case .flagsChanged:
                self.store.updateModifierFlags(event.modifierFlags)
                return event
            case .leftMouseDown, .rightMouseDown, .otherMouseDown:
                self.store.updateModifierFlags(event.modifierFlags)
                if event.window !== self.panel {
                    self.handleOutsideMouseDown(OverlayMouseDown(event))
                }
                return event
            case .keyUp:
                self.store.updateModifierFlags(event.modifierFlags)
                return event
            case .keyDown:
                break
            default:
                return event
            }
            self.store.updateModifierFlags(event.modifierFlags)
            if self.store.isEditingPutboardName {
                if event.keyCode == 53 {
                    self.store.cancelRename()
                    return nil
                }
                return event
            }
            if self.isSearchShortcut(event) {
                self.store.toggleSearch()
                return nil
            }
            if let slot = self.quickPasteSlot(for: event) {
                self.handleQuickPaste(slot: slot)
                return nil
            }
            switch event.keyCode {
            case 53:
                self.handleEscape()
                return nil
            case 51, 117:
                try? self.store.deleteSelectedRegister()
                return nil
            case 123:
                self.store.selectPrevious()
                return nil
            case 124:
                self.store.selectNext()
                return nil
            case 36, 76:
                self.store.commitSelected()
                return nil
            default:
                return event
            }
        }
        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(activeApplicationDidChange(_:)),
            name: NSWorkspace.didActivateApplicationNotification,
            object: nil
        )
        observesAppActivation = true
    }

    private func isSearchShortcut(_ event: NSEvent) -> Bool {
        guard event.keyCode == UInt16(kVK_ANSI_F) else { return false }
        let flags = event.modifierFlags.intersection([.command, .option, .control, .shift])
        return flags == .command
    }

    private func quickPasteSlot(for event: NSEvent) -> Int? {
        guard store.quickPasteModifier.isHeld(in: event.modifierFlags) else { return nil }
        return Self.quickPasteKeyCodes[event.keyCode]
    }

    private func removeDismissMonitors() {
        if let globalMouseMonitor {
            NSEvent.removeMonitor(globalMouseMonitor)
            self.globalMouseMonitor = nil
        }
        if let localKeyMonitor {
            NSEvent.removeMonitor(localKeyMonitor)
            self.localKeyMonitor = nil
        }
        if observesAppActivation {
            NSWorkspace.shared.notificationCenter.removeObserver(
                self,
                name: NSWorkspace.didActivateApplicationNotification,
                object: nil
            )
            observesAppActivation = false
        }
    }

    @objc private func activeApplicationDidChange(_ notification: Notification) {
        guard
            let application = notification.userInfo?[NSWorkspace.applicationUserInfoKey]
                as? NSRunningApplication
        else {
            return
        }
        if application.processIdentifier != ProcessInfo.processInfo.processIdentifier {
            guard isOpen else { return }
            hidePanel()
            clearOutsideInteraction()
        }
    }
}
