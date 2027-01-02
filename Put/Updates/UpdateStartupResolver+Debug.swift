#if PUT_SPARKLE_SUPPORTED
	import Foundation

	extension UpdateStartupResolver {
		static func resolveDebug(
			bundle: Bundle,
			environment: [String: String]
		) -> UpdateStartupDecision {
			let feedString = trimmed(environment[testFeedEnvironmentKey])
			let key = trimmed(environment[testKeyEnvironmentKey])
			guard feedString != nil || key != nil else {
				return .inactive(reason: developmentInactiveReason)
			}
			guard let feedString, let key else {
				return .inactive(
					reason:
						"Both PUT_SPARKLE_TEST_FEED_URL and PUT_SPARKLE_TEST_PUBLIC_KEY are required."
				)
			}
			guard feedString != productionFeedString,
				let url = URL(string: feedString),
				isLoopbackHTTPS(url)
			else {
				return .inactive(
					reason:
						"PUT_SPARKLE_TEST_FEED_URL must be an isolated HTTPS loopback URL."
				)
			}
			guard isValidEd25519PublicKey(key) else {
				return .inactive(
					reason:
						"PUT_SPARKLE_TEST_PUBLIC_KEY is not a valid Ed25519 test key."
				)
			}
			guard let bundleKey = stringValue("SUPublicEDKey", in: bundle),
				bundleKey == key
			else {
				return .inactive(
					reason:
						"PUT_SPARKLE_TEST_PUBLIC_KEY must match this Debug build's test key."
				)
			}
			guard
				let defaultsDomain = stringValue(
					"SUDefaultsDomain",
					in: bundle
				),
				!defaultsDomain.isEmpty,
				defaultsDomain != bundle.bundleIdentifier
			else {
				return .inactive(
					reason: "Debug Sparkle defaults must use an isolated suite."
				)
			}
			return .active(.testFeed(url))
		}

		private static func isLoopbackHTTPS(_ url: URL) -> Bool {
			guard url.scheme?.lowercased() == "https",
				url.user == nil,
				url.password == nil,
				let host = url.host?.lowercased()
			else {
				return false
			}
			return host == "localhost" || host == "127.0.0.1" || host == "::1"
		}

		private static func trimmed(_ value: String?) -> String? {
			guard let value else { return nil }
			let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
			return trimmed.isEmpty ? nil : trimmed
		}
	}
#endif
