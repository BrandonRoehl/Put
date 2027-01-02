import Foundation
import Testing

@testable import Put

struct UpdateStartupConfigurationTests {
	static let validKey = "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA="
	static let testFeed = "https://localhost:8443/appcast.xml"

	func makeBundle(_ info: [String: Any]) throws -> (Bundle, URL) {
		let url = FileManager.default.temporaryDirectory
			.appendingPathComponent(
				"PutUpdateTests-\(UUID().uuidString).bundle"
			)
		let contents = url.appendingPathComponent("Contents", isDirectory: true)
		try FileManager.default.createDirectory(
			at: contents,
			withIntermediateDirectories: true
		)
		var plist = info
		plist["CFBundleIdentifier"] =
			plist["CFBundleIdentifier"] ?? "com.brandonroehl.Put"
		plist["CFBundlePackageType"] = "BNDL"
		let data = try PropertyListSerialization.data(
			fromPropertyList: plist,
			format: .xml,
			options: 0
		)
		try data.write(to: contents.appendingPathComponent("Info.plist"))
		return (try #require(Bundle(url: url)), url)
	}

	func productionInfo() -> [String: Any] {
		[
			"SUFeedURL": UpdateStartupResolver.productionFeedString,
			"SUPublicEDKey": Self.validKey,
			"SUVerifyUpdateBeforeExtraction": true,
			"SURequireSignedFeed": true,
			"SURequireFeedBundleIdentifier": true,
			"SUEnableSystemProfiling": false,
			"SUAllowsPackageUpdates": false,
		]
	}

	func debugInfo() -> [String: Any] {
		[
			"SUPublicEDKey": Self.validKey,
			"SUDefaultsDomain": "com.brandonroehl.Put.SparkleTestDefaults",
		]
	}

	@Test func debugDefaultsToInactiveWithReason() {
		let decision = UpdateStartupResolver.resolve(
			environment: [:],
			isDebugBuild: true,
			isHostedTest: false
		)
		#expect(
			decision
				== .inactive(
					reason: UpdateStartupResolver.developmentInactiveReason
				)
		)
	}

	@Test func hostedTestsBypassStartupEvenWithTestConfiguration() {
		let decision = UpdateStartupResolver.resolve(
			environment: [
				UpdateStartupResolver.testFeedEnvironmentKey: Self.testFeed,
				UpdateStartupResolver.testKeyEnvironmentKey: Self.validKey,
			],
			isDebugBuild: true,
			isHostedTest: true
		)
		#expect(
			decision
				== .inactive(reason: UpdateStartupResolver.hostedTestReason)
		)
	}
}
