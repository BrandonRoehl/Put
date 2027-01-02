import AppKit
import Foundation
import Testing

@testable import Put

@MainActor
extension CaptureRulesModelTests {
	@Test
	func manyExclusionsReuseWarmIconsAcrossVisitsAndActivation() throws {
		let store = try StorageFixtures.makeStore()
		var settings = RulesSettings.standard
		settings.excludedApps = []
		try store.setRulesSettings(settings)
		let fakeClock = FakeClipboardClock()
		let appCount = 120
		let paths = (0..<appCount).map { "/Applications/Sample\($0).app" }
		let existing = Set(paths)
		var fileExistsCalls = 0
		var loadIconCalls = 0
		var installedLookups = 0
		var fallbackCalls = 0
		let provider = AppIconProvider(
			fileExists: { path in
				fileExistsCalls += 1
				return existing.contains(path)
			},
			loadIcon: { path in
				loadIconCalls += 1
				return path.hasPrefix("/Applications/Sample")
					? NSImage(size: NSSize(width: 18, height: 18)) : nil
			},
			installedAppURL: { _ in
				installedLookups += 1
				return nil
			},
			fallbackIcon: {
				fallbackCalls += 1
				return NSImage(size: NSSize(width: 18, height: 18))
			},
			clock: fakeClock
		)
		let model = CaptureRulesModel(
			store: store,
			appChooser: FakeAppChooser(),
			iconProvider: provider
		)
		let apps = zip(paths, 0..<appCount).map { path, index in
			ExcludedApp(
				bundleID: "com.example.sample\(index)",
				name: "Sample \(index)",
				path: path
			)
		}
		model.addApplications(apps)
		let durationClock = ContinuousClock()

		let coldStart = durationClock.now
		model.refreshIcons()
		let coldImages = model.excludedApps.map { model.icon(for: $0) }
		let coldDuration = durationClock.now - coldStart
		#expect(coldImages.count == appCount)
		#expect(fileExistsCalls == appCount)
		#expect(loadIconCalls == appCount)
		#expect(installedLookups == 0)
		#expect(fallbackCalls == 0)

		let visitStart = durationClock.now
		for _ in 0..<3 {
			model.refreshIcons()
			for (index, app) in model.excludedApps.enumerated() {
				#expect(model.icon(for: app) === coldImages[index])
			}
		}
		let visitsDuration = durationClock.now - visitStart
		#expect(fileExistsCalls == appCount)
		#expect(loadIconCalls == appCount)
		#expect(installedLookups == 0)
		#expect(fallbackCalls == 0)

		let delegate = AppDelegate()
		delegate.captureRulesModel = model
		let activationStart = durationClock.now
		delegate.applicationDidBecomeActive(
			Notification(name: NSApplication.didBecomeActiveNotification)
		)
		for (index, app) in model.excludedApps.enumerated() {
			#expect(model.icon(for: app) === coldImages[index])
		}
		let activationDuration = durationClock.now - activationStart
		#expect(fileExistsCalls == appCount)
		#expect(loadIconCalls == appCount)
		#expect(installedLookups == 0)
		#expect(fallbackCalls == 0)

		Attachment.record(
			"Rules icons (\(appCount) exclusions): cold=\(coldDuration), 3 visits=\(visitsDuration), activation=\(activationDuration)",
			named: "Rules icon main-thread timing"
		)
	}

	@Test
	func refreshPreservesSelectionAndAddRemoveBehavior() throws {
		let store = try StorageFixtures.makeStore()
		var settings = RulesSettings.standard
		settings.excludedApps = []
		try store.setRulesSettings(settings)
		let clock = FakeClipboardClock()
		let existing: Set<String> = [
			"/Applications/First.app", "/Applications/Second.app",
		]
		var fileExistsCalls: [String] = []
		var loadIconCalls: [String] = []
		let provider = AppIconProvider(
			fileExists: { path in
				fileExistsCalls.append(path)
				return existing.contains(path)
			},
			loadIcon: { path in
				loadIconCalls.append(path)
				return NSImage(size: NSSize(width: 18, height: 18))
			},
			installedAppURL: { _ in nil },
			fallbackIcon: { NSImage(size: NSSize(width: 18, height: 18)) },
			clock: clock
		)
		let model = CaptureRulesModel(
			store: store,
			appChooser: FakeAppChooser(),
			iconProvider: provider
		)
		let first = ExcludedApp(
			bundleID: "com.example.first",
			name: "First",
			path: "/Applications/First.app"
		)
		let second = ExcludedApp(
			bundleID: "com.example.second",
			name: "Second",
			path: "/Applications/Second.app"
		)
		model.addApplications([first, second])
		model.refreshIcons()
		_ = model.icon(for: first)
		_ = model.icon(for: second)
		#expect(fileExistsCalls == [first.path!, second.path!])

		model.select(bundleID: first.bundleID)
		model.refreshIcons()
		#expect(model.selectedApp == first)
		#expect(fileExistsCalls == [first.path!, second.path!])

		model.removeSelectedApplication()
		#expect(model.selectedBundleID == nil)
		#expect(model.excludedApps == [second])
		model.refreshIcons()
		_ = model.icon(for: second)
		#expect(fileExistsCalls == [first.path!, second.path!])

		let third = ExcludedApp(
			bundleID: "com.example.third",
			name: "Third",
			path: "/Applications/Third.app"
		)
		model.addApplications([third])
		model.refreshIcons()
		#expect(model.icon(for: third) !== model.icon(for: second))
		#expect(fileExistsCalls.count == 3)
		model.select(bundleID: second.bundleID)
		let delegate = AppDelegate()
		delegate.captureRulesModel = model
		delegate.applicationDidBecomeActive(
			Notification(name: NSApplication.didBecomeActiveNotification)
		)
		#expect(model.selectedApp == second)
		model.removeSelectedApplication()
		#expect(model.selectedBundleID == nil)
		#expect(model.excludedApps == [third])
	}
}
