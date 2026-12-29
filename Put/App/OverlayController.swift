import AppKit
import QuartzCore
import SwiftUI

/// Owns the Putboard overlay panel, placement, keyboard handling, and commit flow.
@MainActor
final class OverlayController: NSObject {
    private let store: OverlayStore
    private let menuController: AppMenuController
    private let commitExecutor: CommitExecutor
    var plainTextModifier: PlainTextModifier {
        didSet { store.plainTextModifier = plainTextModifier }
    }
    var modifierFlagsProvider: () -> NSEvent.ModifierFlags
    private var panel: OverlayPanel?
    private var globalMouseMonitor: Any?
    private var localKeyMonitor: Any?
    private var observesAppActivation = false
    private var previousApplication: NSRunningApplication?

    init(
        store: OverlayStore,
        menuController: AppMenuController,
        commitExecutor: CommitExecutor,
        plainTextModifier: PlainTextModifier = .shift,
        modifierFlagsProvider: @escaping () -> NSEvent.ModifierFlags = { NSEvent.modifierFlags }
    ) {
        self.store = store
        self.menuController = menuController
        self.commitExecutor = commitExecutor
        self.plainTextModifier = plainTextModifier
        self.modifierFlagsProvider = modifierFlagsProvider
        super.init()
        store.plainTextModifier = plainTextModifier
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
        if let frontmost = NSWorkspace.shared.frontmostApplication,
            frontmost.processIdentifier != ProcessInfo.processInfo.processIdentifier
        {
            previousApplication = frontmost
        }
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
        guard let panel else {
            store.markDismissed()
            return
        }
        removeDismissMonitors()
        panel.orderOut(nil)
        store.markDismissed()
    }

    func commit(_ register: RegisterSnapshot) {
        guard store.canCommit(register) else { return }
        let plainTextOnly = plainTextModifier.isHeld(in: modifierFlagsProvider())
        guard
            let plan = CommitPlanner.plan(
                for: register,
                plainTextOnly: plainTextOnly,
                fileReferences: store.fileReferences
            )
        else {
            return
        }
        do {
            try commitExecutor.execute(plan) { [weak self] in
                self?.dismiss()
                self?.reactivatePreviousApplication()
            }
        } catch {
            // Writing failed; leave the overlay open so the user can retry.
        }
    }

    private func reactivatePreviousApplication() {
        previousApplication?.activate(options: [])
    }

    private func makePanel() -> OverlayPanel {
        let panel = OverlayPanel(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.hidesOnDeactivate = false
        panel.isMovable = false
        panel.isMovableByWindowBackground = false
        panel.isReleasedWhenClosed = false
        panel.tabbingMode = .disallowed
        panel.animationBehavior = .none
        panel.isFloatingPanel = true
        panel.becomesKeyOnlyIfNeeded = false
        panel.onEscape = { [weak self] in self?.dismiss() }
        panel.contentView = NSHostingView(
            rootView: OverlayRootView(store: store) { [weak self] in
                guard let self else { return }
                self.menuController.popUp(atScreenPoint: NSEvent.mouseLocation)
            }
        )
        return panel
    }

    private func installDismissMonitors() {
        removeDismissMonitors()
        globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        ) { [weak self] _ in
            Task { @MainActor in self?.dismiss() }
        }
        localKeyMonitor = NSEvent.addLocalMonitorForEvents(
            matching: [.keyDown, .flagsChanged]
        ) { [weak self] event in
            guard let self else { return event }
            if event.type == .flagsChanged {
                self.store.updateModifierFlags(event.modifierFlags)
                return event
            }
            if self.store.isEditingPutboardName {
                if event.keyCode == 53 {
                    self.store.cancelRename()
                    return nil
                }
                return event
            }
            switch event.keyCode {
            case 53:
                self.dismiss()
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
            dismiss()
        }
    }
}
