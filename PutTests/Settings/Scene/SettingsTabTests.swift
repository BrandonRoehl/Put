import Testing

@testable import Put

struct SettingsTabTests {
	@Test func resolvesKnownRawValues() {
		#expect(SettingsTab.resolve(rawValue: "general") == .general)
		#expect(SettingsTab.resolve(rawValue: "shortcuts") == .shortcuts)
		#expect(SettingsTab.resolve(rawValue: "rules") == .rules)
		#expect(SettingsTab.resolve(rawValue: "sync") == .sync)
		#expect(SettingsTab.resolve(rawValue: "mcp") == .mcp)
	}

	@Test func resolvesUnavailableRawValueToGeneral() {
		#expect(SettingsTab.resolve(rawValue: "unavailable") == .general)
		#expect(SettingsTab.resolve(rawValue: "") == .general)
	}

	@Test func resolvesUpdatesOnlyWhenThisBuildProvidesIt() {
		let updatesTab = SettingsTab.allCases.first {
			$0.rawValue == "updates"
		}
		#expect(
			SettingsTab.resolve(rawValue: "updates") == (updatesTab ?? .general)
		)
	}
}
