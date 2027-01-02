#if PUT_SPARKLE_SUPPORTED
	import Foundation

	/// Resolves production release configuration or an explicit, isolated Debug test feed.
	enum UpdateStartupResolver {
		static let productionFeedString =
			"https://brandonroehl.github.io/Put/appcast.xml"
		static let productionPublicKeyPlaceholder =
			"REPLACE_WITH_SPARKLE_ED25519_PUBLIC_KEY"
		static let testFeedEnvironmentKey = "PUT_SPARKLE_TEST_FEED_URL"
		static let testKeyEnvironmentKey = "PUT_SPARKLE_TEST_PUBLIC_KEY"
		static let hostedTestReason =
			"Updates are unavailable while running tests."
		static let developmentInactiveReason =
			"Updates are inactive in development builds. Set PUT_SPARKLE_TEST_FEED_URL and "
			+ "PUT_SPARKLE_TEST_PUBLIC_KEY to use an isolated local test feed."

		static func resolve(
			bundle: Bundle = .main,
			environment: [String: String] = ProcessInfo.processInfo.environment,
			isDebugBuild: Bool = UpdateBuild.isDebug,
			isHostedTest: Bool = UpdateBuild.isHostedTest()
		) -> UpdateStartupDecision {
			if isHostedTest {
				return .inactive(reason: hostedTestReason)
			}
			if isDebugBuild {
				return resolveDebug(bundle: bundle, environment: environment)
			}
			return resolveProduction(bundle: bundle)
		}

		static func isValidEd25519PublicKey(_ key: String) -> Bool {
			guard !key.isEmpty, key != productionPublicKeyPlaceholder else {
				return false
			}
			guard let data = Data(base64Encoded: key) else { return false }
			return data.count == 32
		}

		static func stringValue(_ key: String, in bundle: Bundle)
			-> String?
		{
			guard let raw = bundle.object(forInfoDictionaryKey: key) else {
				return nil
			}
			if let string = raw as? String {
				let trimmed = string.trimmingCharacters(
					in: .whitespacesAndNewlines
				)
				return trimmed.isEmpty ? nil : trimmed
			}
			return nil
		}
	}
#endif
