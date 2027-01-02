import Foundation

enum GeneralPreferenceSetting: Equatable {
	case launchAtLogin
	case directPasteEnabled
	case alwaysPastePlainText
	case fileStorageMode
	case pasteImagesAsFiles
	case soundEffectsEnabled
	case showMenuBarIcon
	case showPutDuringScreenSharing
}

enum GeneralPreferenceEdit: Equatable {
	case launchAtLoginRegistration(Bool)
	case launchAtLoginMirror(Bool)
	case directPasteEnabled(Bool)
	case alwaysPastePlainText(Bool)
	case fileStorageMode(FileStorageMode)
	case pasteImagesAsFiles(Bool)
	case soundEffectsEnabled(Bool)
	case showMenuBarIcon(Bool)
	case showPutDuringScreenSharing(Bool)

	var setting: GeneralPreferenceSetting {
		switch self {
		case .launchAtLoginRegistration, .launchAtLoginMirror:
			.launchAtLogin
		case .directPasteEnabled:
			.directPasteEnabled
		case .alwaysPastePlainText:
			.alwaysPastePlainText
		case .fileStorageMode:
			.fileStorageMode
		case .pasteImagesAsFiles:
			.pasteImagesAsFiles
		case .soundEffectsEnabled:
			.soundEffectsEnabled
		case .showMenuBarIcon:
			.showMenuBarIcon
		case .showPutDuringScreenSharing:
			.showPutDuringScreenSharing
		}
	}
}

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
