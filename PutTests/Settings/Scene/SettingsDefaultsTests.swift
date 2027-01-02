#if DEBUG
	import Foundation
	import Testing

	@testable import Put

	struct SettingsDefaultsTests {
		@Test func routesUITestingDefaultsToIsolatedSuite() {
			let suite = SettingsDefaults.defaults(
				arguments: ["--ui-testing"]
			)
			suite.set("rules", forKey: SettingsDefaults.selectedTabKey)

			let isolated = UserDefaults(
				suiteName: SettingsDefaults.uiTestSuiteName
			)
			#expect(
				isolated?.string(forKey: SettingsDefaults.selectedTabKey)
					== "rules"
			)

			SettingsDefaults.resetUITestSuite()
			#expect(
				isolated?.object(forKey: SettingsDefaults.selectedTabKey)
					== nil
			)
		}

		@Test func usesStandardDefaultsOutsideUITesting() {
			#expect(
				SettingsDefaults.defaults(arguments: [])
					=== UserDefaults.standard
			)
		}
	}
#endif
