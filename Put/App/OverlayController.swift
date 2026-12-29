import AppKit
import QuartzCore
import SwiftUI

/// Owns the Putboard overlay panel, its placement, and its dismissal behavior.
@MainActor
final class OverlayController: NSObject {
    private let store: OverlayStore
    private let menuController: AppMenuController
    private var panel: OverlayPanel?
    private var globalMouseMonitor: Any?
    private var localKeyMonitor: Any?
    private var observesAppActivation = false

    init(store: OverlayStore, menuController: AppMenuController) {
        self.store = store
        self.menuController = menuController
        super.init()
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

    func present() {
        let screen = Self.screenContainingMouse()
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

        store.markPresented()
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
            rootView: OverlayRootView { [weak self] in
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
        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) {
            [weak self] event in
            guard event.keyCode == 53 else { return event }
            self?.dismiss()
            return nil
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

    private static func screenContainingMouse() -> NSScreen {
        let mouseLocation = NSEvent.mouseLocation
        if let screen = NSScreen.screens.first(where: { $0.frame.contains(mouseLocation) }) {
            return screen
        }
        return NSScreen.main ?? NSScreen.screens[0]
    }
}
