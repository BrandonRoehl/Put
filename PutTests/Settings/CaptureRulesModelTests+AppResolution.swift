import AppKit
import Foundation
import Observation
import Testing

@testable import Put

extension CaptureRulesModelTests {
	@Test func missingAppIconsUseGenericFallbackAndPathOrInstalledIconsWin() {
		let fallback = NSImage(size: NSSize(width: 16, height: 16))
		let pathIcon = NSImage(size: NSSize(width: 17, height: 17))
		let installedIcon = NSImage(size: NSSize(width: 18, height: 18))
		var existingPaths: Set<String> = []
		var installedURLs: [String: URL] = [:]
		let provider = AppIconProvider(
			fileExists: { existingPaths.contains($0) },
			loadIcon: { path in
				if path == "/Applications/Safari.app" { return pathIcon }
				if path == "/Applications/Notes.app" { return installedIcon }
				return nil
			},
			installedAppURL: { installedURLs[$0] },
			fallbackIcon: { fallback }
		)

		#expect(provider.icon(for: ExcludedApp.keychainAccess) === fallback)
		#expect(provider.icon(for: ExcludedApp.onePassword) === fallback)

		existingPaths.insert("/Applications/Safari.app")
		let safari = ExcludedApp(
			bundleID: "com.apple.Safari",
			name: "Safari",
			path: "/Applications/Safari.app"
		)
		#expect(provider.icon(for: safari) === pathIcon)

		installedURLs["com.apple.Notes"] = URL(
			fileURLWithPath: "/Applications/Notes.app"
		)
		let notes = ExcludedApp(bundleID: "com.apple.Notes", name: "Notes")
		#expect(provider.icon(for: notes) === installedIcon)
	}

	@Test func seededRowsUseInjectedIconProvider() throws {
		let store = try StorageFixtures.makeStore()
		let icons = FakeAppIconProvider()
		let model = CaptureRulesModel(
			store: store,
			appChooser: FakeAppChooser(),
			iconProvider: icons
		)
		for app in model.excludedApps {
			#expect(model.icon(for: app) === icons.fallback)
		}
		#expect(
			icons.requestedBundleIDs == [
				"com.apple.keychainaccess", "com.1password.1password",
			]
		)
	}

	@Test func applicationURLResolvesBundleIDDisplayNameAndPathForAppBundles()
		throws
	{
		let root = FileManager.default.temporaryDirectory
			.appendingPathComponent(
				"PutAppChooser-\(UUID().uuidString)",
				isDirectory: true
			)
		defer { try? FileManager.default.removeItem(at: root) }
		let displayURL = try CaptureRulesTestSupport.makeAppBundle(
			named: "DisplayName.app",
			in: root,
			bundleID: "com.example.display",
			displayName: "Friendly App",
			bundleName: "InternalName"
		)
		let displayApp = try #require(ExcludedApp(applicationURL: displayURL))
		#expect(displayApp.bundleID == "com.example.display")
		#expect(displayApp.name == "Friendly App")
		#expect(displayApp.path == displayURL.path)

		let fallbackURL = try CaptureRulesTestSupport.makeAppBundle(
			named: "FallbackName.app",
			in: root,
			bundleID: "com.example.fallback"
		)
		let fallbackApp = try #require(ExcludedApp(applicationURL: fallbackURL))
		#expect(fallbackApp.name == "FallbackName")

		let textURL = root.appendingPathComponent("NotAnApp.txt")
		try Data("hello".utf8).write(to: textURL)
		#expect(ExcludedApp(applicationURL: textURL) == nil)
	}
}
