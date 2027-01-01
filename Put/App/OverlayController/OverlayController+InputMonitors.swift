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
                self.handleLocalMouseDown(
                    windowNumber: event.window?.windowNumber,
                    modifierFlags: event.modifierFlags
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
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(keyWindowDidChange(_:)),
            name: NSWindow.didBecomeKeyNotification,
            object: nil
        )
        for name in [NSMenu.didBeginTrackingNotification, NSMenu.didEndTrackingNotification] {
            NotificationCenter.default.addObserver(
                self, selector: #selector(menuTrackingChanged(_:)), name: name, object: nil
            )
        }
        store.onAuthenticationChange = { [weak self] in self?.refreshOverlayHotKeys() }
    }

    private func ownsKeyboardInput(in window: NSWindow) -> Bool {
        window === panel || store.isPreviewPopoverWindowNumber(window.windowNumber)
            || store.isFilterPopoverWindowNumber(window.windowNumber)
    }

    var acceptsOverlayShortcuts: Bool {
        guard isOpen, let window = NSApp.keyWindow else { return true }
        return ownsKeyboardInput(in: window)
    }

    @objc private func keyWindowDidChange(_ notification: Notification) {
        refreshOverlayHotKeys()
    }

    @objc private func menuTrackingChanged(_ notification: Notification) {
        let change = notification.name == NSMenu.didBeginTrackingNotification ? 1 : -1
        menuTrackingDepth = max(0, menuTrackingDepth + change)
        refreshOverlayHotKeys()
    }

    private var overlayHotKeysEnabled: Bool {
        isOpen && acceptsOverlayShortcuts && !store.isAuthenticatingRegisterBin
            && panel?.attachedSheet == nil && menuTrackingDepth == 0
    }

    func refreshOverlayHotKeys() {
        guard isOpen else { return }
        let enabled = overlayHotKeysEnabled
        quickPasteHotKeys?.update(isOpen: enabled, modifier: quickPasteModifier)
        // The nonactivating panel can stay visible while another app receives keys.
        guard enabled else {
            overlayHotKeyRegistrar?.unregister(id: GlobalHotKeyID.dismissOverlay)
            return
        }
        overlayHotKeyRegistrar?.register(
            binding: HotKeyBinding(keyCode: UInt32(kVK_Escape), modifiers: 0),
            id: GlobalHotKeyID.dismissOverlay
        ) { [weak self] in
            guard let self, self.overlayHotKeysEnabled else { return }
            self.handleEscape()
        }
    }

    func handleLocalKeyDown(_ event: NSEvent) -> NSEvent? {
        guard !store.isAuthenticatingRegisterBin else { return event }
        if let window = event.window ?? (isOpen ? NSApp.keyWindow : nil),
            !ownsKeyboardInput(in: window)
        {
            return event
        }
        store.updateModifierFlags(event.modifierFlags)
        if store.isEditingRegisterBinName {
            if event.keyCode == 53 {
                store.cancelRename()
                return nil
            }
            return event
        }
        if isSearchShortcut(event) {
            store.dismissPreview()
            if store.isSearchExpanded, !store.isSearchFieldFocused {
                store.requestSearchFieldFocus()
            } else {
                store.toggleSearch()
            }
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
                    window.firstResponder?.tryToPerform(#selector(NSText.copy(_:)), with: nil)
                        == true
                {
                    return nil
                }
                return event
            }
            store.dismissPreview()
            store.commitSelected { [weak self] register in
                self?.commit(register, canCommitValidated: true, allowDirectPaste: false)
            }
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
            if !store.isSearchExpanded, shouldStartSearch(with: event),
                let seed = event.characters
            {
                store.dismissPreview()
                store.expandSearch(seedText: seed)
                return nil
            }
            if store.isSearchExpanded, !store.isSearchFieldFocused,
                shouldStartSearch(with: event), let typed = event.characters
            {
                store.dismissPreview()
                store.queueSearchTypedText(typed)
                store.requestSearchFieldFocus()
                return nil
            }
            return event
        }
    }

    private func shouldStartSearch(with event: NSEvent) -> Bool {
        if let window = event.window, store.isFilterPopoverWindowNumber(window.windowNumber) {
            return false
        }
        let blockers: NSEvent.ModifierFlags = [.command, .option, .control, .function]
        guard event.modifierFlags.intersection(blockers).isEmpty else { return false }
        guard let characters = event.characters, !characters.isEmpty else { return false }
        return characters.unicodeScalars.allSatisfy { scalar in
            !CharacterSet.controlCharacters.contains(scalar)
                && !CharacterSet.whitespacesAndNewlines.contains(scalar)
        }
    }

    func handleLocalMouseDown(windowNumber: Int?, modifierFlags: NSEvent.ModifierFlags) {
        // Local events belong to Put, including Settings, sheets and menus.
        guard let panel, windowNumber == panel.windowNumber else { return }
        store.updateModifierFlags(modifierFlags)
        store.dismissPreview()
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
        if let globalMouseMonitor {
            NSEvent.removeMonitor(globalMouseMonitor)
            self.globalMouseMonitor = nil
        }
        if let localKeyMonitor {
            NSEvent.removeMonitor(localKeyMonitor)
            self.localKeyMonitor = nil
        }
        store.onAuthenticationChange = nil
        menuTrackingDepth = 0
        for name in [
            NSWindow.didBecomeKeyNotification, NSMenu.didBeginTrackingNotification,
            NSMenu.didEndTrackingNotification,
        ] {
            NotificationCenter.default.removeObserver(self, name: name, object: nil)
        }
    }
}
