import AppKit
import Carbon
import Foundation

/// What an in-app mouse-down hit while the overlay is open.
enum OverlayMouseDownTarget: Equatable {
    case previewPopover
    case filterPopover
    case sheet
    case panel
    case outside
}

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
                self.handleLocalMouseDown(
                    windowNumber: event.window?.windowNumber,
                    modifierFlags: event.modifierFlags,
                    mouseDown: OverlayMouseDown(event)
                )
                return event
            case .keyUp:
                self.store.updateModifierFlags(event.modifierFlags)
                return event
            case .keyDown:
                return self.handleLocalKeyDown(event)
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

    func handleLocalKeyDown(_ event: NSEvent) -> NSEvent? {
        store.updateModifierFlags(event.modifierFlags)
        if let panel, event.window?.sheetParent === panel {
            return event
        }
        if store.isEditingRegisterBinName {
            if event.keyCode == 53 {
                store.cancelRename()
                return nil
            }
            return event
        }
        if isSearchShortcut(event) {
            store.dismissPreview()
            store.toggleSearch()
            return nil
        }
        if let slot = quickPasteSlot(for: event) {
            store.dismissPreview()
            handleQuickPaste(slot: slot)
            return nil
        }
        if store.isSearchFieldFocused && event.keyCode != 53 {
            return event
        }
        let flags = event.modifierFlags.intersection([.command, .option, .control, .shift])
        if event.keyCode == UInt16(kVK_ANSI_C), flags == .command {
            if store.isPreviewPresented {
                // The nonactivating panel can receive the shortcut while the selection
                // belongs to the popover. Send Copy to the popover's responder chain.
                if let windowNumber = store.previewPopoverWindowNumber,
                    let window = NSApp.window(withWindowNumber: windowNumber),
                    window.firstResponder?.tryToPerform(#selector(NSText.copy(_:)), with: nil) == true
                {
                    return nil
                }
                return event
            }
            store.dismissPreview()
            store.commitSelected()
            return nil
        }
        if event.keyCode == 49 && flags.isEmpty {
            if !event.isARepeat {
                store.togglePreview()
            }
            return nil
        }
        switch event.keyCode {
        case 53:
            handleEscape()
            return nil
        case 51, 117:
            store.dismissPreview()
            try? store.deleteSelectedRegisters()
            return nil
        case 123:
            store.dismissPreview()
            if event.modifierFlags.contains(.shift) {
                store.extendSelectionPrevious()
            } else {
                store.selectPrevious()
            }
            return nil
        case 124:
            store.dismissPreview()
            if event.modifierFlags.contains(.shift) {
                store.extendSelectionNext()
            } else {
                store.selectNext()
            }
            return nil
        case 36, 76:
            store.dismissPreview()
            store.commitSelected()
            return nil
        default:
            return event
        }
    }

    func mouseDownTarget(forWindowNumber windowNumber: Int?) -> OverlayMouseDownTarget {
        guard let windowNumber else { return .outside }
        if store.isPreviewPopoverWindowNumber(windowNumber) {
            return .previewPopover
        }
        if store.isFilterPopoverWindowNumber(windowNumber) {
            return .filterPopover
        }
        if let panel {
            if windowNumber == panel.attachedSheet?.windowNumber {
                return .sheet
            }
            if windowNumber == panel.windowNumber {
                return .panel
            }
        }
        return .outside
    }

    func handleLocalMouseDown(
        windowNumber: Int?,
        modifierFlags: NSEvent.ModifierFlags,
        mouseDown: OverlayMouseDown
    ) {
        store.updateModifierFlags(modifierFlags)
        switch mouseDownTarget(forWindowNumber: windowNumber) {
        case .previewPopover, .filterPopover, .sheet:
            break
        case .panel:
            store.dismissPreview()
        case .outside:
            handleOutsideMouseDown(mouseDown)
        }
    }

    /// Polls the current modifier state while open; Put stays inactive behind the
    /// non-activating panel, so `.flagsChanged` events are not reliably routed here.
    func startModifierPolling() {
        modifierPoller.start { [weak self] in
            guard let self else { return }
            store.updateModifierFlags(modifierFlagsProvider())
        }
    }

    func stopModifierPolling() {
        modifierPoller.stop()
    }

    private func isSearchShortcut(_ event: NSEvent) -> Bool {
        guard event.keyCode == UInt16(kVK_ANSI_F) else { return false }
        let flags = event.modifierFlags.intersection([.command, .option, .control, .shift])
        return flags == .command
    }

    private func quickPasteSlot(for event: NSEvent) -> Int? {
        let flags = event.modifierFlags.intersection([.command, .option, .control, .shift])
        let quickPasteFlags = store.quickPasteModifier.flags
        let combinedFlags = quickPasteFlags.union(store.plainTextModifier.flags)
        guard flags == quickPasteFlags || flags == combinedFlags else { return nil }
        if store.isSearchFieldFocused,
            flags.intersection([.command, .control]).isEmpty
        {
            return nil
        }
        return Self.quickPasteKeyCodes[event.keyCode]
    }

    func removeDismissMonitors() {
        awaitingAuthenticationReturn = false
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
        handleApplicationActivation(processIdentifier: application.processIdentifier)
    }

    func handleApplicationActivation(processIdentifier: pid_t) {
        guard isOpen else { return }
        // LocalAuthentication can reply before macOS restores the app behind
        // our nonactivating panel. Only that return belongs to the prompt.
        if awaitingAuthenticationReturn, processIdentifier == presentationApplicationPID {
            awaitingAuthenticationReturn = false
            panel?.makeKey()
            return
        }
        guard processIdentifier != ProcessInfo.processInfo.processIdentifier else { return }
        if store.isAuthenticatingRegisterBin {
            awaitingAuthenticationReturn = true
            return
        }
        hidePanel()
        clearOutsideInteraction()
    }
}
