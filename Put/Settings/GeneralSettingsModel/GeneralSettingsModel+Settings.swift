import Foundation

extension GeneralSettingsModel {
	/// Re-reads Direct Paste status without requesting Accessibility permission.
	func refreshDirectPasteStatus() {
		guard let directPasteCoordinator else { return }
		directPaste = directPasteCoordinator.settings()
	}

	func setDirectPasteEnabled(_ enabled: Bool) {
		guard let directPasteCoordinator else { return }
		let edit = GeneralPreferenceEdit.directPasteEnabled(enabled)
		do {
			try directPasteCoordinator.setEnabled(enabled)
		} catch {
			refreshDirectPasteStatus()
			recordPreferenceFailure(
				SettingsSaveFailure(
					kind: .saveFailed,
					message: SettingsSaveCopy.preferenceNotSaved(
						DirectPasteSettings.title
					)
				),
				pending: edit
			)
			return
		}
		refreshDirectPasteStatus()
		clearPreferenceFailure(ifPending: edit)
	}

	func openAccessibilitySystemSettings() {
		directPasteCoordinator?.openSystemSettings()
	}

	func setAlwaysPastePlainText(_ enabled: Bool) {
		persistPreference(
			.alwaysPastePlainText(enabled),
			label: "Always paste as Plain Text",
			write: { try store.setAlwaysPastePlainText(enabled) }
		) {
			alwaysPastePlainText = enabled
			onAlwaysPastePlainTextChange(enabled)
		}
	}

	func setFileStorageMode(_ mode: FileStorageMode) {
		persistPreference(
			.fileStorageMode(mode),
			label: "File and image storage",
			write: { try store.setFileStorageMode(mode) }
		) {
			fileStorageMode = mode
		}
	}

	func setPasteImagesAsFiles(_ enabled: Bool) {
		persistPreference(
			.pasteImagesAsFiles(enabled),
			label: "Paste images as files",
			write: { try store.setPasteImagesAsFiles(enabled) }
		) {
			pasteImagesAsFiles = enabled
		}
	}

	func setSoundEffectsEnabled(_ enabled: Bool) {
		persistPreference(
			.soundEffectsEnabled(enabled),
			label: "Enable sound effects",
			write: { try store.setSoundEffectsEnabled(enabled) }
		) {
			soundEffectsEnabled = enabled
		}
	}

	func setShowMenuBarIcon(_ visible: Bool) {
		persistPreference(
			.showMenuBarIcon(visible),
			label: "Show Put icon in the menu bar",
			write: { try store.setShowMenuBarIcon(visible) }
		) {
			showMenuBarIcon = visible
			onMenuBarVisibilityChange(visible)
		}
	}

	func setShowPutDuringScreenSharing(_ visible: Bool) {
		let edit = GeneralPreferenceEdit.showPutDuringScreenSharing(visible)
		do {
			try store.setShowPutDuringScreenSharing(visible)
		} catch {
			if !visible {
				publishScreenSharingVisibility(false)
				recordPreferenceFailure(
					SettingsSaveFailure(
						kind: .unsavedProtection,
						message: SettingsSaveCopy.screenSharingHiddenUnsaved
					),
					pending: edit
				)
			} else {
				recordPreferenceFailure(
					SettingsSaveFailure(
						kind: .saveFailed,
						message: SettingsSaveCopy.screenSharingStillHidden
					),
					pending: edit
				)
			}
			return
		}
		publishScreenSharingVisibility(visible)
		clearPreferenceFailure(ifPending: edit)
	}

	private func publishScreenSharingVisibility(_ visible: Bool) {
		guard showPutDuringScreenSharing != visible else { return }
		showPutDuringScreenSharing = visible
		onScreenSharingVisibilityChange(visible)
	}

	private func persistPreference(
		_ edit: GeneralPreferenceEdit,
		label: String,
		write: () throws -> Void,
		onSuccess: () -> Void
	) {
		do {
			try write()
		} catch {
			recordPreferenceFailure(
				SettingsSaveFailure(
					kind: .saveFailed,
					message: SettingsSaveCopy.preferenceNotSaved(label)
				),
				pending: edit
			)
			return
		}
		onSuccess()
		clearPreferenceFailure(ifPending: edit)
	}

	func setHistoryCapacityIndex(_ index: Int) {
		let clamped = min(
			max(index, 0),
			HistoryCapacity.allowedCounts.count - 1
		)
		setHistoryCapacity(HistoryCapacity.allowedCounts[clamped])
	}

	func setHistoryCapacity(_ count: Int) {
		guard HistoryCapacity.allowedCounts.contains(count) else { return }
		do {
			try store.setHistoryCapacity(count)
			historyCapacity = count
			onDataChange()
		} catch {
			// Capacity is best-effort; keep showing the canonical stored value after a failed save.
			historyCapacity = (try? store.historyCapacity()) ?? historyCapacity
		}
	}

	@discardableResult
	func clearClipboardHistory() -> ClearClipboardHistoryOutcome {
		do {
			let removed = try store.clearClipboardHistory()
			clearClipboardHistoryError = nil
			if removed > 0 { onDataChange() }
			return .cleared(removed)
		} catch {
			let failureMessage = ClearClipboardHistoryCopy.failureMessage
			clearClipboardHistoryError = failureMessage
			return .failed
		}
	}

	func dismissClearClipboardHistoryError() {
		clearClipboardHistoryError = nil
	}

	func openPasteboardSystemSettings() {
		accessController?.openSystemSettings()
	}
}
