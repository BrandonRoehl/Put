#if PUT_SPARKLE_SUPPORTED
    import Foundation

    /// Where Sparkle should read the appcast feed from for an active updater.
    enum UpdateFeedSource: Equatable, Sendable {
        case applicationInfoPlist
        case testFeed(URL)
    }

    /// Result of resolving whether this launch may construct and start Sparkle.
    enum UpdateStartupDecision: Equatable, Sendable {
        case active(UpdateFeedSource)
        case inactive(reason: String)
    }

    /// Build and launch facts used to keep production updates isolated from tests and development builds.
    enum UpdateBuild {
        static var isDebug: Bool {
            #if DEBUG
                true
            #else
                false
            #endif
        }

        static func isHostedTest(processInfo: ProcessInfo = .processInfo) -> Bool {
            let environment = processInfo.environment
            if environment["XCTestConfigurationFilePath"] != nil
                || environment["XCTestBundlePath"] != nil
            {
                return true
            }
            return NSClassFromString("XCTestCase") != nil
        }
    }

    /// Resolves production release configuration or an explicit, isolated Debug test feed.
    enum UpdateStartupResolver {
        static let productionFeedString = "https://brandonroehl.github.io/Put/appcast.xml"
        static let productionPublicKeyPlaceholder = "RDdb6jKivR41mPdtxGpjJ2EjoVSOXiLP/g+OJyIlNj4="
        static let testFeedEnvironmentKey = "PUT_SPARKLE_TEST_FEED_URL"
        static let testKeyEnvironmentKey = "PUT_SPARKLE_TEST_PUBLIC_KEY"
        static let hostedTestReason = "Updates are unavailable while running tests."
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

        private static func resolveProduction(bundle: Bundle) -> UpdateStartupDecision {
            guard let feed = stringValue("SUFeedURL", in: bundle),
                feed == productionFeedString,
                let url = URL(string: feed),
                url.scheme?.lowercased() == "https"
            else {
                return .inactive(reason: "Production update feed URL is missing or invalid.")
            }
            guard let key = stringValue("SUPublicEDKey", in: bundle),
                isValidEd25519PublicKey(key)
            else {
                return .inactive(reason: "Production Sparkle public key is missing or invalid.")
            }
            guard boolValue("SUVerifyUpdateBeforeExtraction", in: bundle) == true,
                boolValue("SURequireSignedFeed", in: bundle) == true,
                boolValue("SURequireFeedBundleIdentifier", in: bundle) == true
            else {
                return .inactive(reason: "Production Sparkle security settings are incomplete.")
            }
            guard boolValue("SUEnableSystemProfiling", in: bundle) != true,
                boolValue("SUAllowsPackageUpdates", in: bundle) != true
            else {
                return .inactive(
                    reason: "Production Sparkle profiling and package updates must stay off.")
            }
            return .active(.applicationInfoPlist)
        }

        private static func resolveDebug(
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
                    reason: "PUT_SPARKLE_TEST_FEED_URL must be an isolated HTTPS loopback URL."
                )
            }
            guard isValidEd25519PublicKey(key) else {
                return .inactive(
                    reason: "PUT_SPARKLE_TEST_PUBLIC_KEY is not a valid Ed25519 test key.")
            }
            guard let bundleKey = stringValue("SUPublicEDKey", in: bundle), bundleKey == key else {
                return .inactive(
                    reason: "PUT_SPARKLE_TEST_PUBLIC_KEY must match this Debug build's test key."
                )
            }
            guard let defaultsDomain = stringValue("SUDefaultsDomain", in: bundle),
                !defaultsDomain.isEmpty,
                defaultsDomain != bundle.bundleIdentifier
            else {
                return .inactive(reason: "Debug Sparkle defaults must use an isolated suite.")
            }
            return .active(.testFeed(url))
        }

        static func isValidEd25519PublicKey(_ key: String) -> Bool {
            guard !key.isEmpty, key != productionPublicKeyPlaceholder else { return false }
            guard let data = Data(base64Encoded: key) else { return false }
            return data.count == 32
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

        private static func stringValue(_ key: String, in bundle: Bundle) -> String? {
            guard let raw = bundle.object(forInfoDictionaryKey: key) else { return nil }
            if let string = raw as? String {
                let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
                return trimmed.isEmpty ? nil : trimmed
            }
            return nil
        }

        private static func boolValue(_ key: String, in bundle: Bundle) -> Bool? {
            guard let raw = bundle.object(forInfoDictionaryKey: key) else { return nil }
            if let string = raw as? String {
                switch string.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
                case "YES", "TRUE", "1":
                    return true
                case "NO", "FALSE", "0":
                    return false
                default:
                    return nil
                }
            }
            if let number = raw as? NSNumber {
                return number.boolValue
            }
            return nil
        }
    }
#endif
