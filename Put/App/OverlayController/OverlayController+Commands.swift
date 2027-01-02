import AppKit
import Foundation

extension OverlayController {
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
		guard acceptsOverlayShortcuts, !store.isAuthenticatingRegisterBin else {
			return
		}
		if !isOpen {
			present()
		}
		store.showNextRegisterBin()
	}

	func showPreviousRegisterBin() {
		guard acceptsOverlayShortcuts, !store.isAuthenticatingRegisterBin else {
			return
		}
		if !isOpen {
			present()
		}
		store.showPreviousRegisterBin()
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
		guard store.isPresented, acceptsOverlayShortcuts,
			!store.isAuthenticatingRegisterBin
		else {
			return
		}
		let flags = modifierFlagsProvider()
		store.updateModifierFlags(flags)
		store.quickPaste(slot: slot)
	}
}
