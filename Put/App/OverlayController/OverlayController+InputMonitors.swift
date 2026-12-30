import AppKit
import Carbon
import Foundation

extension OverlayController {
    func installDismissMonitors() {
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

    /// Polls the current modifier state while open; Put stays inactive behind the
    /// non-activating panel, so `.flagsChanged` events are not reliably routed here.
    func startModifierPolling() {
        guard modifierPollTask == nil else { return }
        modifierPollTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                do {
                    try await self.modifierPollClock.sleep(for: self.modifierPollInterval)
                } catch {
                    return
                }
                guard !Task.isCancelled else { return }
                self.syncModifierFlags()
            }
        }
    }

    func stopModifierPolling() {
        modifierPollTask?.cancel()
        modifierPollTask = nil
    }

    func syncModifierFlags() {
        store.updateModifierFlags(modifierFlagsProvider())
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

    func removeDismissMonitors() {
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
