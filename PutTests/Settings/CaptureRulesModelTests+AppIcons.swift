import AppKit
import Foundation
import Observation
import Testing

@testable import Put

extension CaptureRulesModelTests {
	@Test func repeatedRowsResolveOnceAndRefreshRecoversPreviouslyMissingApp()
		throws
	{
		let store = try StorageFixtures.makeStore()
		let fallback = NSImage(size: NSSize(width: 29, height: 29))
		let recoveredIcon = NSImage(size: NSSize(width: 30, height: 30))
		let recoveredURL = URL(fileURLWithPath: "/Applications/Later.app")
		var installedURLs: [String: URL] = [:]
		var installedLookups = 0
		let provider = AppIconProvider(
			fileExists: { _ in false },
			loadIcon: { path in
				path == recoveredURL.path ? recoveredIcon : nil
			},
			installedAppURL: { bundleID in
				installedLookups += 1
				return installedURLs[bundleID]
			},
			fallbackIcon: { fallback }
		)
		let model = CaptureRulesModel(
			store: store,
			appChooser: FakeAppChooser(),
			iconProvider: provider
		)
		let later = ExcludedApp(bundleID: "com.example.later", name: "Later")
		model.addApplications([later])

		#expect(model.icon(for: later) === fallback)
		#expect(model.icon(for: later) === fallback)
		#expect(installedLookups == 1)

		let refreshObservation = ObservationFlag()
		withObservationTracking {
			_ = model.icon(for: later)
		} onChange: {
			refreshObservation.record()
		}

		installedURLs[later.bundleID] = recoveredURL
		#expect(model.icon(for: later) === fallback)
		#expect(installedLookups == 1)

		model.refreshIcons()
		#expect(refreshObservation.didChange)

		#expect(model.icon(for: later) === recoveredIcon)
		#expect(installedLookups == 2)
		#expect(model.icon(for: later) === recoveredIcon)
		#expect(installedLookups == 2)
	}

	@Test func addingSelectingAndRemovingAppsKeepsRowIconsDistinct() throws {
		let store = try StorageFixtures.makeStore()
		let fallback = NSImage(size: NSSize(width: 31, height: 31))
		let safariIcon = NSImage(size: NSSize(width: 32, height: 32))
		let betaIcon = NSImage(size: NSSize(width: 33, height: 33))
		let notesIcon = NSImage(size: NSSize(width: 34, height: 34))
		let safari = ExcludedApp(
			bundleID: "com.apple.Safari",
			name: "Safari",
			path: "/Applications/Safari.app"
		)
		let beta = ExcludedApp(
			bundleID: "com.apple.Safari",
			name: "Safari Beta",
			path: "/Applications/Safari Beta.app"
		)
		let notes = ExcludedApp(bundleID: "com.apple.Notes", name: "Notes")
		let installedNotesURL = URL(fileURLWithPath: "/Applications/Notes.app")
		var fileExistsCalls: [String] = []
		var loadIconCalls: [String] = []
		var installedLookups: [String] = []
		let provider = AppIconProvider(
			fileExists: { path in
				fileExistsCalls.append(path)
				return path == safari.path || path == beta.path
			},
			loadIcon: { path in
				loadIconCalls.append(path)
				switch path {
				case safari.path: return safariIcon
				case beta.path: return betaIcon
				case installedNotesURL.path: return notesIcon
				default: return nil
				}
			},
			installedAppURL: { bundleID in
				installedLookups.append(bundleID)
				return bundleID == notes.bundleID ? installedNotesURL : nil
			},
			fallbackIcon: { fallback }
		)
		let model = CaptureRulesModel(
			store: store,
			appChooser: FakeAppChooser(),
			iconProvider: provider
		)
		model.addApplications([safari, notes])

		#expect(model.icon(for: safari) === safariIcon)
		#expect(model.icon(for: notes) === notesIcon)
		#expect(model.icon(for: safari) === safariIcon)
		#expect(model.icon(for: notes) === notesIcon)
		#expect(fileExistsCalls == [safari.path!])
		#expect(installedLookups == [notes.bundleID])
		#expect(loadIconCalls == [safari.path!, installedNotesURL.path])

		model.select(bundleID: safari.bundleID)
		#expect(model.selectedApp == safari)
		#expect(model.icon(for: safari) === safariIcon)
		#expect(model.icon(for: notes) === notesIcon)
		#expect(fileExistsCalls == [safari.path!])
		#expect(installedLookups == [notes.bundleID])
		#expect(loadIconCalls == [safari.path!, installedNotesURL.path])

		model.removeSelectedApplication()
		#expect(model.selectedBundleID == nil)
		#expect(!model.excludedApps.contains(safari))

		model.addApplications([beta])
		#expect(model.excludedApps.contains(beta))
		#expect(model.icon(for: beta) === betaIcon)
		#expect(model.icon(for: notes) === notesIcon)
		#expect(fileExistsCalls == [safari.path!, beta.path!])
		#expect(
			loadIconCalls == [safari.path!, installedNotesURL.path, beta.path!]
		)
	}
}

private nonisolated final class ObservationFlag: @unchecked Sendable {
	private let lock = NSLock()
	private var changed = false

	func record() {
		lock.lock()
		changed = true
		lock.unlock()
	}

	var didChange: Bool {
		lock.lock()
		defer { lock.unlock() }
		return changed
	}
}
