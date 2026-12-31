import Foundation
import Testing

@testable import Put

struct UpdateStartupConfigurationTests {
    private static let validKey = "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA="
    private static let testFeed = "https://localhost:8443/appcast.xml"

    private func makeBundle(_ info: [String: Any]) throws -> (Bundle, URL) {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("PutUpdateTests-\(UUID().uuidString).bundle")
        let contents = url.appendingPathComponent("Contents", isDirectory: true)
        try FileManager.default.createDirectory(
            at: contents,
            withIntermediateDirectories: true
        )
        var plist = info
        plist["CFBundleIdentifier"] = plist["CFBundleIdentifier"] ?? "com.brandonroehl.Put"
        plist["CFBundlePackageType"] = "BNDL"
        let data = try PropertyListSerialization.data(
            fromPropertyList: plist,
            format: .xml,
            options: 0
        )
        try data.write(to: contents.appendingPathComponent("Info.plist"))
        return (try #require(Bundle(url: url)), url)
    }

    private func productionInfo() -> [String: Any] {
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

    private func debugInfo() -> [String: Any] {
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
        #expect(decision == .inactive(reason: UpdateStartupResolver.developmentInactiveReason))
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
        #expect(decision == .inactive(reason: UpdateStartupResolver.hostedTestReason))
    }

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
            environment: [UpdateStartupResolver.testFeedEnvironmentKey: Self.testFeed],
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
                UpdateStartupResolver.testKeyEnvironmentKey: "BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB=",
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
            Issue.record("Expected missing isolated defaults suite to be rejected")
        }
    }

    @Test func productionActivatesOnlyWithCompleteVerifiedConfiguration() throws {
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
        placeholderKey["SUPublicEDKey"] = UpdateStartupResolver.productionPublicKeyPlaceholder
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
                Issue.record("Expected invalid production configuration to be inactive")
            }
        }
    }
}
