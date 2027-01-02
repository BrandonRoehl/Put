import Foundation
import Testing

@testable import Put

private enum GeneralSettingsSaveError: Error {
	case failed
}

extension GeneralSettingsModelTests {
	@Test func menuBarVisibilityFailureDoesNotPublishCallbackAndRetries()
		throws
	{
		let store = try StorageFixtures.makeStore()
		let recorder = VisibilityRecorder()
		let model = GeneralSettingsFixtures.makeModel(
			store: store,
			onMenuBarVisibilityChange: { recorder.record($0) }
		)
		#expect(model.showMenuBarIcon)

		store.injectedSaveFailure = GeneralSettingsSaveError.failed
		model.setShowMenuBarIcon(false)
		#expect(model.showMenuBarIcon)
		#expect(try store.showMenuBarIcon())
		#expect(recorder.values.isEmpty)
		#expect(model.preferenceSaveFailure?.kind == .saveFailed)

		model.setSoundEffectsEnabled(true)
		#expect(model.soundEffectsEnabled)
		#expect(try store.soundEffectsEnabled())
		#expect(try store.showMenuBarIcon())
		#expect(model.preferenceSaveFailure?.kind == .saveFailed)

		model.retryFailedPreferenceSave()
		#expect(!model.showMenuBarIcon)
		#expect(try !store.showMenuBarIcon())
		#expect(recorder.values == [false])
		#expect(model.preferenceSaveFailure == nil)

		let reloaded = GeneralSettingsFixtures.makeModel(store: store)
		#expect(!reloaded.showMenuBarIcon)
	}

	@Test func pasteSoundAndStorageFailuresKeepPreviousValuesAndRetry()
		throws
	{
		let store = try StorageFixtures.makeStore()
		let plainText = VisibilityRecorder()
		let model = GeneralSettingsFixtures.makeModel(
			store: store,
			onAlwaysPastePlainTextChange: { plainText.record($0) }
		)
		#expect(!model.alwaysPastePlainText)
		#expect(model.fileStorageMode == .reference)
		#expect(!model.pasteImagesAsFiles)
		#expect(!model.soundEffectsEnabled)

		store.injectedSaveFailure = GeneralSettingsSaveError.failed
		model.setAlwaysPastePlainText(true)
		#expect(!model.alwaysPastePlainText)
		#expect(try !store.alwaysPastePlainText())
		#expect(plainText.values.isEmpty)
		#expect(model.preferenceSaveFailure?.kind == .saveFailed)
		model.retryFailedPreferenceSave()
		#expect(model.alwaysPastePlainText)
		#expect(try store.alwaysPastePlainText())
		#expect(plainText.values == [true])
		#expect(model.preferenceSaveFailure == nil)

		store.injectedSaveFailure = GeneralSettingsSaveError.failed
		model.setFileStorageMode(.storeCopies)
		#expect(model.fileStorageMode == .reference)
		#expect(try store.fileStorageMode() == .reference)
		#expect(model.preferenceSaveFailure?.kind == .saveFailed)
		model.retryFailedPreferenceSave()
		#expect(model.fileStorageMode == .storeCopies)
		#expect(try store.fileStorageMode() == .storeCopies)
		#expect(model.preferenceSaveFailure == nil)

		store.injectedSaveFailure = GeneralSettingsSaveError.failed
		model.setPasteImagesAsFiles(true)
		#expect(!model.pasteImagesAsFiles)
		#expect(try !store.pasteImagesAsFiles())
		#expect(model.preferenceSaveFailure?.kind == .saveFailed)
		model.retryFailedPreferenceSave()
		#expect(model.pasteImagesAsFiles)
		#expect(try store.pasteImagesAsFiles())
		#expect(model.preferenceSaveFailure == nil)

		store.injectedSaveFailure = GeneralSettingsSaveError.failed
		model.setSoundEffectsEnabled(true)
		#expect(!model.soundEffectsEnabled)
		#expect(try !store.soundEffectsEnabled())
		#expect(model.preferenceSaveFailure?.kind == .saveFailed)
		model.retryFailedPreferenceSave()
		#expect(model.soundEffectsEnabled)
		#expect(try store.soundEffectsEnabled())
		#expect(model.preferenceSaveFailure == nil)

		let reloaded = GeneralSettingsFixtures.makeModel(store: store)
		#expect(reloaded.alwaysPastePlainText)
		#expect(reloaded.fileStorageMode == .storeCopies)
		#expect(reloaded.pasteImagesAsFiles)
		#expect(reloaded.soundEffectsEnabled)
	}

	@Test func screenSharingOffFailureKeepsHiddenForSessionAndRetries()
		throws
	{
		let store = try StorageFixtures.makeStore()
		let recorder = VisibilityRecorder()
		let model = GeneralSettingsFixtures.makeModel(
			store: store,
			onScreenSharingVisibilityChange: { recorder.record($0) }
		)
		#expect(model.showPutDuringScreenSharing)

		store.injectedSaveFailure = GeneralSettingsSaveError.failed
		model.setShowPutDuringScreenSharing(false)
		#expect(!model.showPutDuringScreenSharing)
		#expect(recorder.values == [false])
		#expect(try store.showPutDuringScreenSharing())
		#expect(model.preferenceSaveFailure?.kind == .unsavedProtection)

		model.setSoundEffectsEnabled(true)
		#expect(try store.soundEffectsEnabled())
		#expect(try store.showPutDuringScreenSharing())
		#expect(model.preferenceSaveFailure?.kind == .unsavedProtection)

		model.retryFailedPreferenceSave()
		#expect(!model.showPutDuringScreenSharing)
		#expect(try !store.showPutDuringScreenSharing())
		#expect(recorder.values == [false])
		#expect(model.preferenceSaveFailure == nil)

		let reloaded = GeneralSettingsFixtures.makeModel(store: store)
		#expect(!reloaded.showPutDuringScreenSharing)
	}

	@Test func screenSharingOnFailureKeepsHiddenSessionPolicy() throws {
		let store = try StorageFixtures.makeStore()
		try store.setShowPutDuringScreenSharing(false)
		let recorder = VisibilityRecorder()
		let model = GeneralSettingsFixtures.makeModel(
			store: store,
			onScreenSharingVisibilityChange: { recorder.record($0) }
		)
		#expect(!model.showPutDuringScreenSharing)

		store.injectedSaveFailure = GeneralSettingsSaveError.failed
		model.setShowPutDuringScreenSharing(true)
		#expect(!model.showPutDuringScreenSharing)
		#expect(recorder.values.isEmpty)
		#expect(try !store.showPutDuringScreenSharing())
		#expect(model.preferenceSaveFailure?.kind == .saveFailed)

		model.retryFailedPreferenceSave()
		#expect(model.showPutDuringScreenSharing)
		#expect(try store.showPutDuringScreenSharing())
		#expect(recorder.values == [true])
		#expect(model.preferenceSaveFailure == nil)

		let reloaded = GeneralSettingsFixtures.makeModel(store: store)
		#expect(reloaded.showPutDuringScreenSharing)
	}
}
