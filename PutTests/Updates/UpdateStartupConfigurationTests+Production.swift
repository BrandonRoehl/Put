import Foundation
import Testing

@testable import Put

extension UpdateStartupConfigurationTests {
	@Test func productionActivatesOnlyWithCompleteVerifiedConfiguration() throws
	{
		let (bundle, url) = try makeBundle(productionInfo())
		defer { try? FileManager.default.removeItem(at: url) }

		#expect(
			UpdateStartupResolver.resolve(
				bundle: bundle,
				environment: [:],
				isDebugBuild: false,
				isHostedTest: false
			) == .active(.applicationInfoPlist)
		)

		var invalidCases: [[String: Any]] = []
		var missingFeed = productionInfo()
		missingFeed["SUFeedURL"] = nil
		invalidCases.append(missingFeed)
		var wrongFeed = productionInfo()
		wrongFeed["SUFeedURL"] = "https://example.com/appcast.xml"
		invalidCases.append(wrongFeed)
		var placeholderKey = productionInfo()
		placeholderKey["SUPublicEDKey"] =
			UpdateStartupResolver.productionPublicKeyPlaceholder
		invalidCases.append(placeholderKey)
		var missingVerify = productionInfo()
		missingVerify["SUVerifyUpdateBeforeExtraction"] = false
		invalidCases.append(missingVerify)
		var missingSignedFeed = productionInfo()
		missingSignedFeed["SURequireSignedFeed"] = false
		invalidCases.append(missingSignedFeed)
		var missingBundleID = productionInfo()
		missingBundleID["SURequireFeedBundleIdentifier"] = false
		invalidCases.append(missingBundleID)
		var profiling = productionInfo()
		profiling["SUEnableSystemProfiling"] = true
		invalidCases.append(profiling)
		var packageUpdates = productionInfo()
		packageUpdates["SUAllowsPackageUpdates"] = true
		invalidCases.append(packageUpdates)

		for info in invalidCases {
			let (invalidBundle, invalidURL) = try makeBundle(info)
			defer { try? FileManager.default.removeItem(at: invalidURL) }
			let decision = UpdateStartupResolver.resolve(
				bundle: invalidBundle,
				environment: [:],
				isDebugBuild: false,
				isHostedTest: false
			)
			if case .active = decision {
				Issue.record(
					"Expected invalid production configuration to be inactive"
				)
			}
		}
	}
}
