import Foundation

extension GeneralSettingsModel {
	func restoreLaunchAtLogin(hasStoredValue: Bool) {
		if hasStoredValue {
			let actual = launchAtLoginService.isEnabled
			launchAtLoginEnabled = actual
			do {
				try store.setLaunchAtLogin(actual)
			} catch {
				recordLaunchAtLoginFailure(
					kind: .launchAtLoginNotSaved,
					message: SettingsSaveCopy.launchAtLoginNotSaved,
					pending: .launchAtLoginMirror(actual)
				)
			}
			return
		}

		let requested = GeneralSettingDefaults.launchAtLogin
		var registrationError: Error?
		do {
			try launchAtLoginService.setEnabled(requested)
		} catch {
			registrationError = error
		}
		let actual = launchAtLoginService.isEnabled
		launchAtLoginEnabled = actual
		do {
			try store.setLaunchAtLogin(actual)
		} catch {
			recordLaunchAtLoginFailure(
				kind: .launchAtLoginNotSaved,
				message: SettingsSaveCopy.launchAtLoginNotSaved,
				pending: .launchAtLoginMirror(actual)
			)
			return
		}
		if registrationError != nil || actual != requested {
			recordLaunchAtLoginFailure(
				kind: .launchAtLoginRefused,
				message: SettingsSaveCopy.launchAtLoginRefused,
				pending: .launchAtLoginRegistration(requested)
			)
		}
	}

	func setLaunchAtLoginEnabled(_ enabled: Bool) {
		attemptLaunchAtLoginChange(enabled)
	}

	func attemptLaunchAtLoginChange(_ enabled: Bool) {
		var registrationError: Error?
		do {
			try launchAtLoginService.setEnabled(enabled)
		} catch {
			registrationError = error
		}
		let actual = launchAtLoginService.isEnabled
		guard registrationError == nil, actual == enabled else {
			launchAtLoginEnabled = actual
			recordLaunchAtLoginFailure(
				kind: .launchAtLoginRefused,
				message: SettingsSaveCopy.launchAtLoginRefused,
				pending: .launchAtLoginRegistration(enabled)
			)
			return
		}
		launchAtLoginEnabled = actual
		mirrorLaunchAtLogin(
			actual,
			pendingEdit: .launchAtLoginRegistration(enabled)
		)
	}

	func mirrorLaunchAtLogin(
		_ actual: Bool,
		pendingEdit: GeneralPreferenceEdit
	) {
		do {
			try store.setLaunchAtLogin(actual)
		} catch {
			recordLaunchAtLoginFailure(
				kind: .launchAtLoginNotSaved,
				message: SettingsSaveCopy.launchAtLoginNotSaved,
				pending: .launchAtLoginMirror(actual)
			)
			return
		}
		clearPreferenceFailure(ifPending: pendingEdit)
	}

	private func recordLaunchAtLoginFailure(
		kind: SettingsSaveFailure.Kind,
		message: String,
		pending edit: GeneralPreferenceEdit
	) {
		recordPreferenceFailure(
			SettingsSaveFailure(kind: kind, message: message),
			pending: edit
		)
	}
}
