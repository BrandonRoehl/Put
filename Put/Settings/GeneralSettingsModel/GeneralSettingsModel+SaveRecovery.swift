import Foundation

extension GeneralSettingsModel {
	func recordPreferenceFailure(
		_ failure: SettingsSaveFailure,
		pending edit: GeneralPreferenceEdit
	) {
		preferenceSaveFailure = failure
		pendingPreferenceEdit = edit
	}

	func clearPreferenceFailure(ifPending edit: GeneralPreferenceEdit) {
		guard pendingPreferenceEdit?.setting == edit.setting else { return }
		preferenceSaveFailure = nil
		pendingPreferenceEdit = nil
	}

	func retryFailedPreferenceSave() {
		guard let pending = pendingPreferenceEdit else { return }
		switch pending {
		case .launchAtLoginRegistration(let enabled):
			attemptLaunchAtLoginChange(enabled)
		case .launchAtLoginMirror(let actual):
			mirrorLaunchAtLogin(
				actual,
				pendingEdit: .launchAtLoginMirror(actual)
			)
		case .directPasteEnabled(let enabled):
			setDirectPasteEnabled(enabled)
		case .alwaysPastePlainText(let enabled):
			setAlwaysPastePlainText(enabled)
		case .fileStorageMode(let mode):
			setFileStorageMode(mode)
		case .pasteImagesAsFiles(let enabled):
			setPasteImagesAsFiles(enabled)
		case .soundEffectsEnabled(let enabled):
			setSoundEffectsEnabled(enabled)
		case .showMenuBarIcon(let visible):
			setShowMenuBarIcon(visible)
		case .showPutDuringScreenSharing(let visible):
			setShowPutDuringScreenSharing(visible)
		}
	}
}
