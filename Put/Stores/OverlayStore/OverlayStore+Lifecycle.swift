import AppKit
import Foundation

extension OverlayStore {
	func markPresented(preferClipboardHistory: Bool = false) {
		invalidatePendingUnlockAction()
		sessionUnlockedRegisterBinIDs.removeAll()
		isFilterPopoverPresented = false
		isSuggestionListPresented = false
		dismissedRegisterCounts = nil
		isPresented = true
		loadRegisterBins(enforceActiveAccessibility: false)
		if preferClipboardHistory {
			activeRegisterBinID = RegisterBinIdentifiers.clipboardHistory
			let storedLastViewed =
				(try? store?.lastViewedRegisterBinID()) ?? nil
			let storedLastViewedIsLocked: Bool
			if let storedLastViewed,
				registerBins.contains(where: { $0.id == storedLastViewed })
			{
				storedLastViewedIsLocked = !isRegisterBinAccessible(
					storedLastViewed
				)
			} else {
				storedLastViewedIsLocked = false
			}
			if !storedLastViewedIsLocked {
				persistLastViewedRegisterBin(activeRegisterBinID)
			}
		} else {
			restoreLastViewedRegisterBin()
		}
		isSearchFieldFocused = false
		resetBoardPresentationAndLoadRegisters()
	}

	func markDismissed() {
		invalidatePendingUnlockAction()
		sessionUnlockedRegisterBinIDs.removeAll()
		if isPresented {
			dismissedRegisterCounts = (
				active: activeRegisterSummaries.count,
				visible: visibleRegisterSummaries.count
			)
		}
		isPresented = false
		dismissPreview()
		setSelectedRegisterID(nil)
		isPlainTextModifierHeld = false
		isQuickPasteModifierHeld = false
		isSearchExpanded = false
		isSearchFieldFocused = false
		pendingSearchTypedText = ""
		filterPopoverWindowNumber = nil
		isFilterPopoverPresented = false
		isSuggestionListPresented = false
		pendingSearchTypedText = ""
		search.reset(in: searchScope)
		searchSelectionBeforeSearch = nil
		searchSessionDidMutate = false
		editingRegisterBinID = nil
		searchResetToken += 1
		scrollToStartToken += 1
		clearLazyRegisterData()
		viewportGeometry = nil
	}

	func updateModifierFlags(_ flags: NSEvent.ModifierFlags) {
		let plainTextHeld = plainTextModifier.isHeld(in: flags)
		let quickPasteHeld = quickPasteModifier.isHeld(in: flags)
		if plainTextHeld != isPlainTextModifierHeld {
			isPlainTextModifierHeld = plainTextHeld
		}
		if quickPasteHeld != isQuickPasteModifierHeld {
			isQuickPasteModifierHeld = quickPasteHeld
		}
	}

	/// Quick Paste badge for a 1-based visible slot, only while its modifier is held.
	func quickPasteBadge(for slot: Int) -> String? {
		guard isQuickPasteModifierHeld,
			slot >= 1,
			slot <= 9,
			slot
				<= (dismissedRegisterCounts?.visible
					?? visibleRegisterSummaries.count)
		else {
			return nil
		}
		return "\(quickPasteModifier.displayGlyph)\(slot)"
	}

	func quickPasteBadge(forRegisterID id: UUID) -> String? {
		guard isQuickPasteModifierHeld,
			let index = visibleRegisterSummaries.prefix(9).firstIndex(where: {
				$0.id == id
			})
		else {
			return nil
		}
		return "\(quickPasteModifier.displayGlyph)\(index + 1)"
	}

	/// Reloads the active RegisterBin while keeping selection when it still exists.
	func reloadRegisters(preservingPreview: Bool = false) {
		// Capture and Sync also notify us while closed. Opening always reloads.
		guard isPresented else { return }
		search.invalidate()
		if isSearchExpanded {
			scheduleSearchSourceAppsLoad()
		}
		scheduleLazySummaryLoad(
			completion: .reload(
				hadSearchCriteria: hasSearchCriteria,
				preservingPreview: preservingPreview
			)
		)
	}
}
