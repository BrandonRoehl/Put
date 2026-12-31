import Foundation
import Testing

@testable import Put

struct UpdateEntitlementsTests {
    private static var repositoryRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    private static func targetBlock(named name: String, in project: String) throws -> String {
        let marker = "\"name\": \"\(name)\",\n      \"id\": \""
        let start = try #require(project.range(of: marker)?.lowerBound)
        let remainder = project[start...]
        if let end = remainder.range(of: "\n    }, {")?.lowerBound {
            return String(remainder[..<end])
        }
        return String(remainder)
    }

    @Test func sparklePackageAndProductLinkOnlyToDirectTarget() throws {
        let project = try String(
            contentsOf: Self.repositoryRoot.appendingPathComponent("Put.xcodeproj/project.xcproj"),
            encoding: .utf8
        )
        #expect(project.contains("\"repository\": \"https://github.com/sparkle-project/Sparkle\""))
        #expect(project.contains("\"version\": \"2.11.2\""))
        #expect(project.contains("\"product-name\": \"Sparkle\""))

        let direct = try Self.targetBlock(named: "Put", in: project)
        let macAppStore = try Self.targetBlock(named: "Put MAS", in: project)
        #expect(direct.contains("\"PUT_SPARKLE_SUPPORTED\": \"YES\""))
        #expect(direct.contains("PUT_SPARKLE_SUPPORTED"))
        #expect(!macAppStore.contains("Sparkle"))
        #expect(!macAppStore.contains("PUT_SPARKLE_SUPPORTED"))
        #expect(!macAppStore.contains("SUFeedURL"))
        #expect(!macAppStore.contains("SUPublicEDKey"))
    }

    @Test func productionSparkleKeysOnlyAppearInDirectReleaseSettings() throws {
        let project = try String(
            contentsOf: Self.repositoryRoot.appendingPathComponent("Put.xcodeproj/project.xcproj"),
            encoding: .utf8
        )
        let direct = try Self.targetBlock(named: "Put", in: project)
        #expect(direct.contains("\"INFOPLIST_PREPROCESS\": \"YES\""))
        #expect(
            direct.contains(
                "\"INFOPLIST_PREPROCESSOR_DEFINITIONS[config=Release]\": \"PUT_SPARKLE_PRODUCTION_CONFIG=1\""
            )
        )
        #expect(
            direct.contains(
                "\"INFOPLIST_PREPROCESSOR_DEFINITIONS[config=Debug]\": \"PUT_SPARKLE_DEBUG_CONFIG=1\""
            )
        )
        #expect(!direct.contains("INFOPLIST_KEY_SU"))
        #expect(direct.contains("Validate Sparkle Release Configuration"))

        let sharedPlist = try String(
            contentsOf: Self.repositoryRoot.appendingPathComponent("Config/Put-Info.plist"),
            encoding: .utf8
        )
        let xcconfig = try String(
            contentsOf: Self.repositoryRoot.appendingPathComponent("Config/Put.xcconfig"),
            encoding: .utf8
        )
        #expect(xcconfig.contains("SPARKLE_PRODUCTION_PUBLIC_ED_KEY = RDdb6jKivR41mPdtxGpjJ2EjoVSOXiLP/g+OJyIlNj4="))
        #expect(xcconfig.contains("SPARKLE_DEV_PUBLIC_ED_KEY = svAuDucTtMvGthE3p3pum5P0FS4E4v7I6XXxBHVXu98="))
        #expect(sharedPlist.contains("UTExportedTypeDeclarations"))
        #expect(sharedPlist.contains("PUT_SPARKLE_PRODUCTION_CONFIG"))
        #expect(sharedPlist.contains("https:&#47;&#47;brandonroehl.github.io/Put/appcast.xml"))
        #expect(sharedPlist.contains("<string>$(SPARKLE_PRODUCTION_PUBLIC_ED_KEY)</string>"))
        #expect(sharedPlist.contains("<string>$(SPARKLE_DEV_PUBLIC_ED_KEY)</string>"))
        #expect(!sharedPlist.contains("RDdb6jKivR41mPdtxGpjJ2EjoVSOXiLP/g+OJyIlNj4="))
        #expect(sharedPlist.contains("SUVerifyUpdateBeforeExtraction"))
        #expect(sharedPlist.contains("SURequireSignedFeed"))
        #expect(sharedPlist.contains("SURequireFeedBundleIdentifier"))
        #expect(sharedPlist.contains("PUT_SPARKLE_DEBUG_CONFIG"))
        #expect(sharedPlist.contains("SUDefaultsDomain"))
        #expect(sharedPlist.contains("<key>SUScheduledCheckInterval</key>"))
        #expect(sharedPlist.contains("<integer>86400</integer>"))
        #expect(sharedPlist.contains("<key>SUScheduledImpatientCheckInterval</key>"))
        #expect(sharedPlist.contains("<integer>2678400</integer>"))
        #expect(sharedPlist.contains("<key>SUAutomaticallyUpdate</key>"))

        let script = try String(
            contentsOf: Self.repositoryRoot.appendingPathComponent(
                "Scripts/validate-sparkle-config.sh"
            ),
            encoding: .utf8
        )
        #expect(script.contains("PUT_SPARKLE_PRODUCTION_CONFIG"))
        #expect(script.contains("SPARKLE_PRODUCTION_PUBLIC_ED_KEY"))
        #expect(script.contains("Config/Put.xcconfig"))
        #expect(!script.contains("RDdb6jKivR41mPdtxGpjJ2EjoVSOXiLP/g+OJyIlNj4="))
    }

    @Test func updatesTabAndViewAreGatedByDirectCompileCondition() throws {
        let root = Self.repositoryRoot
        let tab = try String(
            contentsOf: root.appendingPathComponent("Put/Settings/Scene/SettingsTab.swift"),
            encoding: .utf8
        )
        #expect(tab.contains("#if PUT_SPARKLE_SUPPORTED"))
        #expect(tab.contains("case updates"))
        let sceneView = try String(
            contentsOf: root.appendingPathComponent("Put/Views/Settings/SettingsSceneView.swift"),
            encoding: .utf8
        )
        #expect(sceneView.contains("#if PUT_SPARKLE_SUPPORTED"))
        #expect(sceneView.contains("SettingsUpdatesView"))
        let updatesView = try String(
            contentsOf: root.appendingPathComponent("Put/Views/Settings/SettingsUpdatesView.swift"),
            encoding: .utf8
        )
        #expect(updatesView.hasPrefix("#if PUT_SPARKLE_SUPPORTED"))
        #expect(updatesView.contains("View Release History"))
        #expect(updatesView.contains("Automatically check for updates"))
        #expect(updatesView.contains("Automatically download and install updates"))
        #expect(updatesView.contains("lastCheckText"))
        #expect(updatesView.contains("UpdateNotificationPresentation.remindersTitle"))
        #expect(updatesView.contains("openNotificationSettingsTitle"))
        #expect(updatesView.contains("updateRemindersEnabled"))
    }

    @Test func localNotificationCodeIsDirectOnlyAndKeepsPushEntitlement() throws {
        let root = Self.repositoryRoot
        for path in [
            "Put/Updates/UpdateNotifications.swift",
            "Put/Updates/SystemUpdateNotificationService.swift",
        ] {
            let source = try String(
                contentsOf: root.appendingPathComponent(path),
                encoding: .utf8
            )
            #expect(source.hasPrefix("#if PUT_SPARKLE_SUPPORTED"))
        }
        let service = try String(
            contentsOf: root.appendingPathComponent(
                "Put/Updates/SystemUpdateNotificationService.swift"
            ),
            encoding: .utf8
        )
        #expect(service.contains("UNUserNotificationCenter"))
        #expect(service.contains("[.banner, .list]"))
        #expect(service.contains("requestAuthorization"))

        let appDelegate = try String(
            contentsOf: root.appendingPathComponent("Put/App/AppDelegate/AppDelegate.swift"),
            encoding: .utf8
        )
        #expect(appDelegate.contains("updateController?.handleAppActivation()"))
        #expect(appDelegate.contains("updateController?.handleInteractiveUse()"))
        let composition = try String(
            contentsOf: root.appendingPathComponent(
                "Put/App/AppDelegate/AppDelegate+Composition.swift"
            ),
            encoding: .utf8
        )
        #expect(composition.contains("launchReason == .manual"))
        #expect(composition.contains("handleInteractiveUse()"))

        let entitlements = try Data(
            contentsOf: root.appendingPathComponent("Config/Put.entitlements")
        )
        let plist = try #require(
            try PropertyListSerialization.propertyList(from: entitlements, format: nil)
                as? [String: Any]
        )
        #expect(plist["com.apple.developer.aps-environment"] as? String == "development")
    }

    @Test func packageResolutionPinsSparkle2112() throws {
        let resolved = try String(
            contentsOf: Self.repositoryRoot.appendingPathComponent(
                "Put.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved"
            ),
            encoding: .utf8
        )
        #expect(resolved.contains("\"identity\" : \"sparkle\""))
        #expect(resolved.contains("\"version\" : \"2.11.2\""))
        #expect(resolved.contains("\"revision\" : \"436ee087635f9632a2337e3f8ad0d91a6daeff65\""))
    }
}
