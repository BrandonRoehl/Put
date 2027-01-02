import Foundation
import Testing

@testable import Put

extension UpdateStartupConfigurationTests {
	@Test func debugRequiresExplicitLoopbackFeedAndMatchingTestKey() throws {
		let (bundle, url) = try makeBundle(debugInfo())
		defer { try? FileManager.default.removeItem(at: url) }

		let active = UpdateStartupResolver.resolve(
			bundle: bundle,
			environment: [
				UpdateStartupResolver.testFeedEnvironmentKey: Self.testFeed,
				UpdateStartupResolver.testKeyEnvironmentKey: Self.validKey,
			],
			isDebugBuild: true,
			isHostedTest: false
		)
		#expect(
			active
				== .active(.testFeed(URL(string: Self.testFeed)!))
		)

		let partial = UpdateStartupResolver.resolve(
			bundle: bundle,
			environment: [
				UpdateStartupResolver.testFeedEnvironmentKey: Self.testFeed
			],
			isDebugBuild: true,
			isHostedTest: false
		)
		if case .inactive(let reason) = partial {
			#expect(reason.contains("Both"))
		} else {
			Issue.record("Expected partial test configuration to be inactive")
		}

		for feed in [
			"http://localhost:8443/appcast.xml",
			"https://example.com/appcast.xml",
			UpdateStartupResolver.productionFeedString,
		] {
			let decision = UpdateStartupResolver.resolve(
				bundle: bundle,
				environment: [
					UpdateStartupResolver.testFeedEnvironmentKey: feed,
					UpdateStartupResolver.testKeyEnvironmentKey: Self.validKey,
				],
				isDebugBuild: true,
				isHostedTest: false
			)
			if case .active = decision {
				Issue.record("Expected feed \(feed) to be rejected")
			}
		}

		let mismatch = UpdateStartupResolver.resolve(
			bundle: bundle,
			environment: [
				UpdateStartupResolver.testFeedEnvironmentKey: Self.testFeed,
				UpdateStartupResolver.testKeyEnvironmentKey:
					"BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB=",
			],
			isDebugBuild: true,
			isHostedTest: false
		)
		if case .active = mismatch {
			Issue.record("Expected mismatched test key to be rejected")
		}

		let placeholder = UpdateStartupResolver.resolve(
			bundle: bundle,
			environment: [
				UpdateStartupResolver.testFeedEnvironmentKey: Self.testFeed,
				UpdateStartupResolver.testKeyEnvironmentKey:
					UpdateStartupResolver.productionPublicKeyPlaceholder,
			],
			isDebugBuild: true,
			isHostedTest: false
		)
		if case .active = placeholder {
			Issue.record("Expected placeholder test key to be rejected")
		}
	}

	@Test func debugRequiresIsolatedDefaultsSuite() throws {
		let (bundle, url) = try makeBundle(["SUPublicEDKey": Self.validKey])
		defer { try? FileManager.default.removeItem(at: url) }

		let decision = UpdateStartupResolver.resolve(
			bundle: bundle,
			environment: [
				UpdateStartupResolver.testFeedEnvironmentKey: Self.testFeed,
				UpdateStartupResolver.testKeyEnvironmentKey: Self.validKey,
			],
			isDebugBuild: true,
			isHostedTest: false
		)
		if case .active = decision {
			Issue.record(
				"Expected missing isolated defaults suite to be rejected"
			)
		}
	}
}
