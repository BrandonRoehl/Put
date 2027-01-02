import AppKit
import Foundation
import Testing

@testable import Put

struct AppIconProviderTests {
	@Test func repeatedRenderingOfUnchangedAppsResolvesOncePerApp() {
		let fallback = NSImage(size: NSSize(width: 16, height: 16))
		let pathIcon = NSImage(size: NSSize(width: 17, height: 17))
		let installedIcon = NSImage(size: NSSize(width: 18, height: 18))
		let existingPaths: Set<String> = ["/Applications/Safari.app"]
		let installedURLs: [String: URL] = [
			"com.apple.Notes": URL(fileURLWithPath: "/Applications/Notes.app")
		]
		var fileExistsCalls = 0
		var loadIconCalls: [String] = []
		var installedAppCalls: [String] = []
		var fallbackCalls = 0
		let provider = AppIconProvider(
			fileExists: { path in
				fileExistsCalls += 1
				return existingPaths.contains(path)
			},
			loadIcon: { path in
				loadIconCalls.append(path)
				if path == "/Applications/Safari.app" { return pathIcon }
				if path == "/Applications/Notes.app" { return installedIcon }
				return nil
			},
			installedAppURL: { bundleID in
				installedAppCalls.append(bundleID)
				return installedURLs[bundleID]
			},
			fallbackIcon: {
				fallbackCalls += 1
				return fallback
			}
		)
		let safari = ExcludedApp(
			bundleID: "com.apple.Safari",
			name: "Safari",
			path: "/Applications/Safari.app"
		)
		let notes = ExcludedApp(bundleID: "com.apple.Notes", name: "Notes")
		let missing = ExcludedApp(
			bundleID: "com.example.missing",
			name: "Missing"
		)

		for _ in 0..<3 {
			#expect(provider.icon(for: safari) === pathIcon)
			#expect(provider.icon(for: notes) === installedIcon)
			#expect(provider.icon(for: missing) === fallback)
		}

		#expect(fileExistsCalls == 1)
		#expect(
			loadIconCalls == [
				"/Applications/Safari.app", "/Applications/Notes.app",
			]
		)
		#expect(
			installedAppCalls == ["com.apple.Notes", "com.example.missing"]
		)
		#expect(fallbackCalls == 1)
	}

	@Test func resolutionRunsReentrantlyOnMainActor() {
		let firstIcon = NSImage(size: NSSize(width: 25, height: 25))
		let secondIcon = NSImage(size: NSSize(width: 26, height: 26))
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
		var reentrantResult: NSImage?
		var resolvedOnMainActor = false
		var provider: AppIconProvider!
		provider = AppIconProvider(
			fileExists: { _ in true },
			loadIcon: { path in
				MainActor.assumeIsolated {
					resolvedOnMainActor = true
				}
				if path == "/Applications/First.app" {
					reentrantResult = provider.icon(for: second)
					return firstIcon
				}
				return secondIcon
			},
			installedAppURL: { _ in nil },
			fallbackIcon: { NSImage(size: NSSize(width: 1, height: 1)) }
		)

		#expect(provider.icon(for: first) === firstIcon)
		#expect(reentrantResult === secondIcon)
		#expect(resolvedOnMainActor)
	}
}
