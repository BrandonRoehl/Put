import Foundation

/// User Defaults routing for Settings window presentation preferences.
enum SettingsDefaults {
	static let selectedTabKey = "SettingsSelectedTab"
	static let initialSizeAppliedKey = "PutSettingsRefreshInitialSizeApplied"

	#if DEBUG
		static let uiTestSuiteName =
			"com.brandonroehl.Put.UITests.Settings"

		/// Clears only the isolated UI-test settings suite at fixture start.
		static func resetUITestSuite() {
			UserDefaults(suiteName: uiTestSuiteName)?
				.removePersistentDomain(forName: uiTestSuiteName)
		}
	#endif

	static var current: UserDefaults {
		defaults(arguments: ProcessInfo.processInfo.arguments)
	}

	static func defaults(arguments: [String]) -> UserDefaults {
		#if DEBUG
			if arguments.contains("--ui-testing"),
				let suite = UserDefaults(suiteName: uiTestSuiteName)
			{
				return suite
			}
		#endif
		return .standard
	}
}
