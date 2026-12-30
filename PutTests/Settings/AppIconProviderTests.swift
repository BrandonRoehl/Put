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
        let missing = ExcludedApp(bundleID: "com.example.missing", name: "Missing")

        for _ in 0..<3 {
            #expect(provider.icon(for: safari) === pathIcon)
            #expect(provider.icon(for: notes) === installedIcon)
            #expect(provider.icon(for: missing) === fallback)
        }

        #expect(fileExistsCalls == 1)
        #expect(loadIconCalls == ["/Applications/Safari.app", "/Applications/Notes.app"])
        #expect(installedAppCalls == ["com.apple.Notes", "com.example.missing"])
        #expect(fallbackCalls == 1)
    }

    @Test func cacheIdentitySeparatesDuplicateBundleIDsAndLocations() {
        let firstIcon = NSImage(size: NSSize(width: 20, height: 20))
        let secondIcon = NSImage(size: NSSize(width: 21, height: 21))
        let installedIcon = NSImage(size: NSSize(width: 22, height: 22))
        let otherBundleIcon = NSImage(size: NSSize(width: 23, height: 23))
        let fallback = NSImage(size: NSSize(width: 24, height: 24))
        let provider = AppIconProvider(
            fileExists: { path in
                path == "/Applications/First/Duplicate.app"
                    || path == "/Applications/Second/Duplicate.app"
                    || path == "/Applications/Other.app"
            },
            loadIcon: { path in
                switch path {
                case "/Applications/First/Duplicate.app": return firstIcon
                case "/Applications/Second/Duplicate.app": return secondIcon
                case "/Applications/Installed/Duplicate.app": return installedIcon
                case "/Applications/Other.app": return otherBundleIcon
                default: return nil
                }
            },
            installedAppURL: { bundleID in
                if bundleID == "com.example.duplicate" {
                    return URL(fileURLWithPath: "/Applications/Installed/Duplicate.app")
                }
                return nil
            },
            fallbackIcon: { fallback }
        )
        let first = ExcludedApp(
            bundleID: "com.example.duplicate",
            name: "First",
            path: "/Applications/First/Duplicate.app"
        )
        let second = ExcludedApp(
            bundleID: "com.example.duplicate",
            name: "Second",
            path: "/Applications/Second/Duplicate.app"
        )
        let installed = ExcludedApp(bundleID: "com.example.duplicate", name: "Installed")
        let other = ExcludedApp(
            bundleID: "com.example.other",
            name: "Other",
            path: "/Applications/Other.app"
        )

        #expect(provider.icon(for: first) === firstIcon)
        #expect(provider.icon(for: second) === secondIcon)
        #expect(provider.icon(for: installed) === installedIcon)
        #expect(provider.icon(for: other) === otherBundleIcon)
        #expect(provider.icon(for: first) === firstIcon)
        #expect(provider.icon(for: second) === secondIcon)
        #expect(provider.icon(for: installed) === installedIcon)
        #expect(provider.icon(for: other) === otherBundleIcon)
        let invalidOther = ExcludedApp(
            bundleID: "com.example.other",
            name: "Invalid",
            path: "/Missing/Other.app"
        )
        #expect(provider.icon(for: invalidOther) === fallback)
        let nowhere = ExcludedApp(bundleID: "com.example.nowhere", name: "Missing")
        #expect(provider.icon(for: nowhere) === fallback)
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

    @Test func invalidatingCacheReevaluatesPriorFailure() {
        let fallback = NSImage(size: NSSize(width: 27, height: 27))
        let recoveredIcon = NSImage(size: NSSize(width: 28, height: 28))
        let recoveredURL = URL(fileURLWithPath: "/Applications/Recovered.app")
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
        let app = ExcludedApp(bundleID: "com.example.recovered", name: "Recovered")

        #expect(provider.icon(for: app) === fallback)
        #expect(provider.icon(for: app) === fallback)
        #expect(installedLookups == 1)

        installedURLs[app.bundleID] = recoveredURL
        #expect(provider.icon(for: app) === fallback)
        #expect(installedLookups == 1)

        provider.invalidateCache()
        #expect(provider.icon(for: app) === recoveredIcon)
        #expect(installedLookups == 2)
    }
}
