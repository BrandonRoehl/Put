import Foundation
import Testing

@testable import Put

extension UpdateEntitlementsTests {
	@Test func sparklePackageAndProductLinkOnlyToDirectTarget() throws {
		let project = try String(
			contentsOf: Self.repositoryRoot.appendingPathComponent(
				"Put.xcodeproj/project.xcproj"
			),
			encoding: .utf8
		)
		#expect(
			project.contains(
				"\"repository\": \"https://github.com/sparkle-project/Sparkle\""
			)
		)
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

	@Test func updatesTabAndViewAreGatedByDirectCompileCondition() throws {
		let root = Self.repositoryRoot
		let tab = try String(
			contentsOf: root.appendingPathComponent(
				"Put/Settings/Scene/SettingsTab.swift"
			),
			encoding: .utf8
		)
		#expect(tab.contains("#if PUT_SPARKLE_SUPPORTED"))
		#expect(tab.contains("case updates"))
		let sceneView = try String(
			contentsOf: root.appendingPathComponent(
				"Put/Views/Settings/SettingsSceneView.swift"
			),
			encoding: .utf8
		)
		#expect(sceneView.contains("#if PUT_SPARKLE_SUPPORTED"))
		#expect(sceneView.contains("SettingsUpdatesView"))
		let updatesView = try String(
			contentsOf: root.appendingPathComponent(
				"Put/Views/Settings/SettingsUpdatesView.swift"
			),
			encoding: .utf8
		)
		#expect(updatesView.hasPrefix("#if PUT_SPARKLE_SUPPORTED"))
		#expect(updatesView.contains("View Release History"))
		#expect(updatesView.contains("Automatically check for updates"))
		#expect(
			updatesView.contains("Automatically download and install updates")
		)
		#expect(updatesView.contains("lastCheckText"))
		#expect(
			updatesView.contains(
				"UpdateNotificationPresentation.remindersTitle"
			)
		)
		#expect(updatesView.contains("openNotificationSettingsTitle"))
		#expect(updatesView.contains("updateRemindersEnabled"))
	}

	@Test func localNotificationCodeIsDirectOnlyAndKeepsPushEntitlement() throws
	{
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
			contentsOf: root.appendingPathComponent(
				"Put/App/AppDelegate/AppDelegate.swift"
			),
			encoding: .utf8
		)
		#expect(appDelegate.contains("updateController?.handleAppActivation()"))
		#expect(
			appDelegate.contains("updateController?.handleInteractiveUse()")
		)
		let composition = try String(
			contentsOf: root.appendingPathComponent(
				"Put/App/AppDelegate/AppDelegate+LaunchCompletion.swift"
			),
			encoding: .utf8
		)
		#expect(composition.contains("launchReason == .manual"))
		#expect(composition.contains("handleInteractiveUse()"))

		let entitlements = try Data(
			contentsOf: root.appendingPathComponent("Config/Put.entitlements")
		)
		let plist = try #require(
			try PropertyListSerialization.propertyList(
				from: entitlements,
				format: nil
			)
				as? [String: Any]
		)
		#expect(
			plist["com.apple.developer.aps-environment"] as? String
				== "development"
		)
	}
}
