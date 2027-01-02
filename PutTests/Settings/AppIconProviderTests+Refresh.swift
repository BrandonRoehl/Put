import AppKit
import Foundation
import Testing

@testable import Put

extension AppIconProviderTests {
	@Test func refreshPrunesKeysForMovedAndRemovedApps() {
		let clock = FakeClipboardClock()
		let oldIcon = NSImage(size: NSSize(width: 44, height: 44))
		let newIcon = NSImage(size: NSSize(width: 45, height: 45))
		var fileExistsCalls: [String] = []
		var loadIconCalls: [String] = []
		let oldPath = "/Applications/Old.app"
		let newPath = "/Applications/New.app"
		let provider = AppIconProvider(
			fileExists: { path in
				fileExistsCalls.append(path)
				return path == oldPath || path == newPath
			},
			loadIcon: { path in
				loadIconCalls.append(path)
				if path == oldPath { return oldIcon }
				if path == newPath { return newIcon }
				return nil
			},
			installedAppURL: { _ in nil },
			fallbackIcon: { NSImage(size: NSSize(width: 1, height: 1)) },
			clock: clock
		)
		let old = ExcludedApp(
			bundleID: "com.example.moved",
			name: "Moved",
			path: oldPath
		)
		let new = ExcludedApp(
			bundleID: "com.example.moved",
			name: "Moved",
			path: newPath
		)

		#expect(provider.icon(for: old) === oldIcon)
		provider.refreshCache(for: [new])
		#expect(provider.icon(for: new) === newIcon)
		#expect(provider.icon(for: old) === oldIcon)
		#expect(fileExistsCalls == [oldPath, newPath, oldPath])
		#expect(loadIconCalls == [oldPath, newPath, oldPath])

		provider.refreshCache(for: [])
		#expect(provider.icon(for: new) === newIcon)
		#expect(fileExistsCalls == [oldPath, newPath, oldPath, newPath])
	}

	@Test func staleSuccessRevalidationIsBoundedPerRefresh() {
		let clock = FakeClipboardClock()
		let count = AppIconProvider.maxStaleRevalidationsPerRefresh + 5
		let paths = (0..<count).map { "/Applications/App\($0).app" }
		var fileExistsCalls = 0
		let provider = AppIconProvider(
			fileExists: { _ in
				fileExistsCalls += 1
				return true
			},
			loadIcon: { path in
				NSImage(size: NSSize(width: 20, height: 20))
			},
			installedAppURL: { _ in nil },
			fallbackIcon: { NSImage(size: NSSize(width: 1, height: 1)) },
			clock: clock
		)
		let apps = paths.enumerated().map { index, path in
			ExcludedApp(
				bundleID: "com.example.app\(index)",
				name: "App \(index)",
				path: path
			)
		}
		for app in apps {
			_ = provider.icon(for: app)
		}
		#expect(fileExistsCalls == count)

		clock.nowDate = clock.nowDate.addingTimeInterval(
			AppIconProvider.revalidationInterval
		)
		provider.refreshCache(for: apps)
		for app in apps {
			_ = provider.icon(for: app)
		}
		#expect(
			fileExistsCalls
				== count + AppIconProvider.maxStaleRevalidationsPerRefresh
		)

		provider.refreshCache(for: apps)
		for app in apps {
			_ = provider.icon(for: app)
		}
		#expect(fileExistsCalls == count * 2)
	}

	@Test func explicitInvalidationClearsWarmSuccessesToo() {
		let clock = FakeClipboardClock()
		let icon = NSImage(size: NSSize(width: 46, height: 46))
		var fileExistsCalls = 0
		var loadIconCalls = 0
		let provider = AppIconProvider(
			fileExists: { _ in
				fileExistsCalls += 1
				return true
			},
			loadIcon: { _ in
				loadIconCalls += 1
				return icon
			},
			installedAppURL: { _ in nil },
			fallbackIcon: { NSImage(size: NSSize(width: 1, height: 1)) },
			clock: clock
		)
		let app = ExcludedApp(
			bundleID: "com.example.cached",
			name: "Cached",
			path: "/Applications/Cached.app"
		)

		#expect(provider.icon(for: app) === icon)
		provider.refreshCache(for: [app])
		#expect(provider.icon(for: app) === icon)
		#expect(fileExistsCalls == 1)
		#expect(loadIconCalls == 1)

		provider.invalidateCache()
		#expect(provider.icon(for: app) === icon)
		#expect(fileExistsCalls == 2)
		#expect(loadIconCalls == 2)
	}
}
