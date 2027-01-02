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
				.keyDown, .keyUp, .flagsChanged, .leftMouseDown,
				.rightMouseDown, .otherMouseDown,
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
		for name in [
			NSMenu.didBeginTrackingNotification,
			NSMenu.didEndTrackingNotification,
		] {
			NotificationCenter.default.addObserver(
				self,
				selector: #selector(menuTrackingChanged(_:)),
				name: name,
				object: nil
			)
		}
		store.onAuthenticationChange = { [weak self] in
			self?.refreshOverlayHotKeys()
		}
	}

	func ownsKeyboardInput(in window: NSWindow) -> Bool {
		window === panel
			|| store.isPreviewPopoverWindowNumber(window.windowNumber)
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
		let change =
			notification.name == NSMenu.didBeginTrackingNotification ? 1 : -1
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
			overlayHotKeyRegistrar?.unregister(
				id: GlobalHotKeyID.dismissOverlay
			)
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
			NSWindow.didBecomeKeyNotification,
			NSMenu.didBeginTrackingNotification,
			NSMenu.didEndTrackingNotification,
		] {
			NotificationCenter.default.removeObserver(
				self,
				name: name,
				object: nil
			)
		}
	}
}
