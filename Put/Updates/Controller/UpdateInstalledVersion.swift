#if PUT_SPARKLE_SUPPORTED
	import Foundation

	/// Installed bundle identity shown in the Updates tab.
	struct UpdateInstalledVersion: Equatable, Sendable {
		let displayVersion: String
		let buildVersion: String

		static func current(bundle: Bundle = .main) -> UpdateInstalledVersion {
			let info = bundle.infoDictionary ?? [:]
			let display =
				(info["CFBundleShortVersionString"] as? String) ?? "Unknown"
			let build = (info["CFBundleVersion"] as? String) ?? "Unknown"
			return UpdateInstalledVersion(
				displayVersion: display,
				buildVersion: build
			)
		}
	}
#endif
