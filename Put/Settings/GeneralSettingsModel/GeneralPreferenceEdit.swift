import Foundation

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
