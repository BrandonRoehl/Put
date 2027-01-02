import AppKit
import Carbon
import Foundation

extension OverlayController {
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
		let flags = event.modifierFlags.intersection([
			.command, .option, .control, .shift,
		])
		if event.keyCode == UInt16(kVK_ANSI_C), flags == .command {
			if store.isPreviewPresented {
				// The nonactivating panel can receive the shortcut while the selection
				// belongs to the popover. Send Copy to the popover's responder chain.
				if let windowNumber = store.previewPopoverWindowNumber,
					let window = NSApp.window(withWindowNumber: windowNumber),
					window.firstResponder?.tryToPerform(
						#selector(NSText.copy(_:)),
						with: nil
					)
						== true
				{
					return nil
				}
				return event
			}
			store.dismissPreview()
			store.commitSelected { [weak self] register in
				self?.commit(
					register,
					canCommitValidated: true,
					allowDirectPaste: false
				)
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
		if let window = event.window,
			store.isFilterPopoverWindowNumber(window.windowNumber)
		{
			return false
		}
		let blockers: NSEvent.ModifierFlags = [
			.command, .option, .control, .function,
		]
		guard event.modifierFlags.intersection(blockers).isEmpty else {
			return false
		}
		guard let characters = event.characters, !characters.isEmpty else {
			return false
		}
		return characters.unicodeScalars.allSatisfy { scalar in
			!CharacterSet.controlCharacters.contains(scalar)
				&& !CharacterSet.whitespacesAndNewlines.contains(scalar)
		}
	}

	func handleLocalMouseDown(
		windowNumber: Int?,
		modifierFlags: NSEvent.ModifierFlags
	) {
		// Local events belong to Put, including Settings, sheets and menus.
		guard let panel, windowNumber == panel.windowNumber else { return }
		store.updateModifierFlags(modifierFlags)
		store.dismissPreview()
	}

	private func isSearchShortcut(_ event: NSEvent) -> Bool {
		guard event.keyCode == UInt16(kVK_ANSI_F) else { return false }
		let flags = event.modifierFlags.intersection([
			.command, .option, .control, .shift,
		])
		return flags == .command
	}

	private func quickPasteSlot(for event: NSEvent) -> Int? {
		let flags = event.modifierFlags.intersection([
			.command, .option, .control, .shift,
		])
		let quickPasteFlags = store.quickPasteModifier.flags
		let combinedFlags = quickPasteFlags.union(store.plainTextModifier.flags)
		guard flags == quickPasteFlags || flags == combinedFlags else {
			return nil
		}
		if store.isSearchFieldFocused,
			flags.intersection([.command, .control]).isEmpty
		{
			return nil
		}
		return Self.quickPasteKeyCodes[event.keyCode]
	}
}
