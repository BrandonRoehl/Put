import Foundation
import Testing

@testable import Put

private enum RulesModelSaveError: Error {
	case failed
}

extension CaptureRulesModelTests {
	@Test func addExclusionFailureKeepsProtectionEffectiveAndRetries()
		throws
	{
		let store = try StorageFixtures.makeStore()
		let clock = FakeClipboardClock()
		var callbacks: [CaptureRules] = []
		let model = CaptureRulesModel(
			store: store,
			appChooser: FakeAppChooser(),
			iconProvider: FakeAppIconProvider(),
			clock: clock,
			onRulesChange: { callbacks.append($0) }
		)
		let safari = ExcludedApp(
			bundleID: "com.apple.Safari",
			name: "Safari"
		)
		clock.nowDate = Date(timeIntervalSince1970: 1_800_000_000)
		store.injectedSaveFailure = RulesModelSaveError.failed

		model.addApplications([safari])
		#expect(model.excludedApps.contains(safari))
		#expect(model.captureRules.isExcluded(bundleID: safari.bundleID))
		#expect(callbacks.count == 1)
		#expect(callbacks.last == model.captureRules)
		#expect(model.rulesSaveFailure?.kind == .unsavedProtection)
		#expect(model.lastUpdatedAt == nil)
		#expect(try !store.rulesSettings().excludedApps.contains(safari))

		try store.setSetting("ok", forKey: "test.unrelated")
		#expect(try !store.rulesSettings().excludedApps.contains(safari))
		#expect(model.captureRules.isExcluded(bundleID: safari.bundleID))

		model.retryRulesSave()
		#expect(try store.rulesSettings().excludedApps.contains(safari))
		#expect(model.rulesSaveFailure == nil)
		#expect(model.lastUpdatedAt == clock.nowDate)
		#expect(callbacks.count == 1)

		let reloaded = CaptureRulesModel(
			store: store,
			appChooser: FakeAppChooser(),
			iconProvider: FakeAppIconProvider(),
			clock: clock
		)
		#expect(reloaded.excludedApps.contains(safari))
		#expect(reloaded.captureRules == model.captureRules)
	}

	@Test func removeExclusionFailureAvoidsSilentRemovalAndRetries()
		throws
	{
		let store = try StorageFixtures.makeStore()
		let clock = FakeClipboardClock()
		var callbacks: [CaptureRules] = []
		let model = CaptureRulesModel(
			store: store,
			appChooser: FakeAppChooser(),
			iconProvider: FakeAppIconProvider(),
			clock: clock,
			onRulesChange: { callbacks.append($0) }
		)
		let keychainID = ExcludedApp.keychainAccessBundleID
		model.select(bundleID: keychainID)
		clock.nowDate = Date(timeIntervalSince1970: 1_800_000_001)
		store.injectedSaveFailure = RulesModelSaveError.failed

		model.removeSelectedApplication()
		#expect(
			model.excludedApps.contains { $0.bundleID == keychainID }
		)
		#expect(model.captureRules.isExcluded(bundleID: keychainID))
		#expect(model.selectedBundleID == keychainID)
		#expect(callbacks.isEmpty)
		#expect(model.rulesSaveFailure?.kind == .unsavedProtection)
		#expect(model.lastUpdatedAt == nil)
		#expect(
			try store.rulesSettings().excludedApps.contains {
				$0.bundleID == keychainID
			}
		)

		try store.setSetting("ok", forKey: "test.unrelated")
		#expect(
			try store.rulesSettings().excludedApps.contains {
				$0.bundleID == keychainID
			}
		)

		model.retryRulesSave()
		#expect(
			!model.excludedApps.contains { $0.bundleID == keychainID }
		)
		#expect(model.selectedBundleID == nil)
		#expect(
			try !store.rulesSettings().excludedApps.contains {
				$0.bundleID == keychainID
			}
		)
		#expect(callbacks.count == 1)
		#expect(callbacks.last == model.captureRules)
		#expect(model.rulesSaveFailure == nil)
		#expect(model.lastUpdatedAt == clock.nowDate)

		let reloaded = CaptureRulesModel(
			store: store,
			appChooser: FakeAppChooser(),
			iconProvider: FakeAppIconProvider(),
			clock: clock
		)
		#expect(
			!reloaded.excludedApps.contains { $0.bundleID == keychainID }
		)
	}
}
