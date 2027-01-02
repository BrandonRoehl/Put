import AppKit
import Foundation
import Testing

@testable import Put

extension CaptureRulesModelTests {
	@Test func rulesVisitKeepsWarmIconsAndRetriesPreviouslyMissingApp() throws {
		let store = try StorageFixtures.makeStore()
		var settings = RulesSettings.standard
		settings.excludedApps = []
		try store.setRulesSettings(settings)
		let fallback = NSImage(size: NSSize(width: 35, height: 35))
		let safariIcon = NSImage(size: NSSize(width: 36, height: 36))
		let laterIcon = NSImage(size: NSSize(width: 37, height: 37))
		let existing: Set<String> = ["/Applications/Safari.app"]
		let laterURL = URL(fileURLWithPath: "/Applications/Later.app")
		var installedURLs: [String: URL] = [:]
		var fileExistsCalls: [String] = []
		var loadIconCalls: [String] = []
		var installedLookups: [String] = []
		var fallbackCalls = 0
		let provider = AppIconProvider(
			fileExists: { path in
				fileExistsCalls.append(path)
				return existing.contains(path)
			},
			loadIcon: { path in
				loadIconCalls.append(path)
				if path == "/Applications/Safari.app" { return safariIcon }
				if path == laterURL.path { return laterIcon }
				return nil
			},
			installedAppURL: { bundleID in
				installedLookups.append(bundleID)
				return installedURLs[bundleID]
			},
			fallbackIcon: {
				fallbackCalls += 1
				return fallback
			}
		)
		let model = CaptureRulesModel(
			store: store,
			appChooser: FakeAppChooser(),
			iconProvider: provider
		)
		let safari = ExcludedApp(
			bundleID: "com.apple.Safari",
			name: "Safari",
			path: "/Applications/Safari.app"
		)
		let later = ExcludedApp(bundleID: "com.example.later", name: "Later")
		model.addApplications([safari, later])

		model.refreshIcons()
		#expect(model.icon(for: safari) === safariIcon)
		#expect(model.icon(for: later) === fallback)
		#expect(fileExistsCalls == ["/Applications/Safari.app"])
		#expect(loadIconCalls == ["/Applications/Safari.app"])
		#expect(installedLookups == ["com.example.later"])
		#expect(fallbackCalls == 1)

		installedURLs[later.bundleID] = laterURL
		model.refreshIcons()
		#expect(model.icon(for: safari) === safariIcon)
		#expect(model.icon(for: later) === laterIcon)
		#expect(fileExistsCalls == ["/Applications/Safari.app"])
		#expect(
			loadIconCalls == ["/Applications/Safari.app", laterURL.path]
		)
		#expect(
			installedLookups == ["com.example.later", "com.example.later"]
		)
		#expect(fallbackCalls == 1)

		#expect(model.icon(for: safari) === safariIcon)
		#expect(model.icon(for: later) === laterIcon)
		#expect(fileExistsCalls == ["/Applications/Safari.app"])
		#expect(
			loadIconCalls == ["/Applications/Safari.app", laterURL.path]
		)
	}

	@Test
	func activationRevalidatesStaleIconsAndImmediatelyRetriesMisses() throws {
		let store = try StorageFixtures.makeStore()
		var settings = RulesSettings.standard
		settings.excludedApps = []
		try store.setRulesSettings(settings)
		let clock = FakeClipboardClock()
		let fallback = NSImage(size: NSSize(width: 38, height: 38))
		let safariIcon = NSImage(size: NSSize(width: 39, height: 39))
		let updatedSafariIcon = NSImage(size: NSSize(width: 40, height: 40))
		let notesIcon = NSImage(size: NSSize(width: 41, height: 41))
		let movedNotesIcon = NSImage(size: NSSize(width: 42, height: 42))
		let laterIcon = NSImage(size: NSSize(width: 43, height: 43))
		var existingPaths: Set<String> = ["/Applications/Safari.app"]
		var iconPaths: [String: NSImage] = [
			"/Applications/Safari.app": safariIcon,
			"/Applications/Notes.app": notesIcon,
		]
		var installedURLs: [String: URL] = [
			"com.apple.Notes": URL(
				fileURLWithPath: "/Applications/Notes.app"
			)
		]
		var fileExistsCalls: [String] = []
		var loadIconCalls: [String] = []
		var installedLookups: [String] = []
		let provider = AppIconProvider(
			fileExists: { path in
				fileExistsCalls.append(path)
				return existingPaths.contains(path)
			},
			loadIcon: { path in
				loadIconCalls.append(path)
				return iconPaths[path]
			},
			installedAppURL: { bundleID in
				installedLookups.append(bundleID)
				return installedURLs[bundleID]
			},
			fallbackIcon: { fallback },
			clock: clock
		)
		let model = CaptureRulesModel(
			store: store,
			appChooser: FakeAppChooser(),
			iconProvider: provider
		)
		let safari = ExcludedApp(
			bundleID: "com.apple.Safari",
			name: "Safari",
			path: "/Applications/Safari.app"
		)
		let notes = ExcludedApp(bundleID: "com.apple.Notes", name: "Notes")
		let later = ExcludedApp(bundleID: "com.example.later", name: "Later")
		model.addApplications([safari, notes, later])

		model.refreshIcons()
		#expect(model.icon(for: safari) === safariIcon)
		#expect(model.icon(for: notes) === notesIcon)
		#expect(model.icon(for: later) === fallback)
		#expect(fileExistsCalls == ["/Applications/Safari.app"])
		#expect(
			loadIconCalls == [
				"/Applications/Safari.app", "/Applications/Notes.app",
			]
		)
		#expect(installedLookups == ["com.apple.Notes", "com.example.later"])
		model.select(bundleID: notes.bundleID)

		let delegate = AppDelegate()
		delegate.captureRulesModel = model
		let laterURL = URL(fileURLWithPath: "/Applications/Later.app")
		installedURLs[later.bundleID] = laterURL
		iconPaths[laterURL.path] = laterIcon
		delegate.applicationDidBecomeActive(
			Notification(name: NSApplication.didBecomeActiveNotification)
		)
		#expect(model.icon(for: safari) === safariIcon)
		#expect(model.icon(for: notes) === notesIcon)
		#expect(model.icon(for: later) === laterIcon)
		#expect(fileExistsCalls == ["/Applications/Safari.app"])
		#expect(
			loadIconCalls == [
				"/Applications/Safari.app", "/Applications/Notes.app",
				laterURL.path,
			]
		)
		#expect(
			installedLookups == [
				"com.apple.Notes", "com.example.later", "com.example.later",
			]
		)
		#expect(model.selectedApp == notes)

		clock.nowDate = clock.nowDate.addingTimeInterval(
			AppIconProvider.revalidationInterval
		)
		iconPaths["/Applications/Safari.app"] = updatedSafariIcon
		let movedNotesURL = URL(
			fileURLWithPath: "/Applications/NotesMoved.app"
		)
		installedURLs[notes.bundleID] = movedNotesURL
		iconPaths[movedNotesURL.path] = movedNotesIcon
		delegate.applicationDidBecomeActive(
			Notification(name: NSApplication.didBecomeActiveNotification)
		)
		#expect(model.icon(for: safari) === updatedSafariIcon)
		#expect(model.icon(for: notes) === movedNotesIcon)
		#expect(model.icon(for: later) === laterIcon)
		#expect(model.selectedApp == notes)
	}
}
