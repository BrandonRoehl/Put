import AppKit
import Foundation

/// Injectable icon seam for excluded application rows.
protocol AppIconProviding: AnyObject {
	func icon(for app: ExcludedApp) -> NSImage
	/// Retries misses and bounded stale entries while keeping fresh icons warm.
	func refreshCache(for apps: [ExcludedApp])
	/// Clears every cached resolution so later lookups observe changes on disk.
	func invalidateCache()
}

extension AppIconProviding {
	func refreshCache(for apps: [ExcludedApp]) {}
	func invalidateCache() {}
}

/// Resolves an app icon from a stored path or installed bundle ID, with a generic fallback.
@MainActor
final class AppIconProvider: AppIconProviding {
	/// Successful resolutions older than this revalidate on a later refresh.
	static let revalidationInterval: TimeInterval = 300
	/// Bounds stale icons evicted per refresh; visible rows resolve them lazily.
	static let maxStaleRevalidationsPerRefresh = 32

	private struct CacheKey: Hashable {
		let bundleID: String
		let path: String?
	}

	private struct CachedIcon {
		let image: NSImage
		let resolvedAt: Date
	}

	private let fileExists: (String) -> Bool
	private let loadIcon: (String) -> NSImage?
	private let installedAppURL: (String) -> URL?
	private let fallbackIcon: () -> NSImage
	private let clock: any ClipboardClock
	private var successes: [CacheKey: CachedIcon] = [:]
	private var fallbackResults: [CacheKey: NSImage] = [:]

	init(
		fileExists: @escaping (String) -> Bool = {
			FileManager.default.fileExists(atPath: $0)
		},
		loadIcon: @escaping (String) -> NSImage? = {
			NSWorkspace.shared.icon(forFile: $0)
		},
		installedAppURL: @escaping (String) -> URL? = {
			NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0)
		},
		fallbackIcon: (() -> NSImage)? = nil,
		clock: (any ClipboardClock)? = nil
	) {
		self.fileExists = fileExists
		self.loadIcon = loadIcon
		self.installedAppURL = installedAppURL
		self.fallbackIcon =
			fallbackIcon ?? { SourceAppIconResolver.fallbackIcon() }
		self.clock = clock ?? SystemClipboardClock()
	}

	func icon(for app: ExcludedApp) -> NSImage {
		let key = CacheKey(bundleID: app.bundleID, path: app.path)
		if let cached = successes[key] {
			return cached.image
		}
		if let fallback = fallbackResults[key] {
			return fallback
		}
		if let icon = resolveIcon(for: app) {
			successes[key] = CachedIcon(
				image: icon,
				resolvedAt: clock.now()
			)
			return icon
		}
		let fallback = fallbackIcon()
		fallbackResults[key] = fallback
		return fallback
	}

	func refreshCache(for apps: [ExcludedApp]) {
		let activeKeys = Set(
			apps.map { CacheKey(bundleID: $0.bundleID, path: $0.path) }
		)
		successes = successes.filter { activeKeys.contains($0.key) }
		fallbackResults.removeAll()
		let now = clock.now()
		let staleKeys =
			successes
			.filter {
				now.timeIntervalSince($0.value.resolvedAt)
					>= Self.revalidationInterval
			}
			.sorted { $0.value.resolvedAt < $1.value.resolvedAt }
			.prefix(Self.maxStaleRevalidationsPerRefresh)
			.map(\.key)
		for key in staleKeys {
			successes.removeValue(forKey: key)
		}
	}

	func invalidateCache() {
		successes.removeAll()
		fallbackResults.removeAll()
	}

	private func resolveIcon(for app: ExcludedApp) -> NSImage? {
		if let path = app.path, fileExists(path), let icon = loadIcon(path) {
			return icon
		}
		if let url = installedAppURL(app.bundleID),
			let icon = loadIcon(url.path)
		{
			return icon
		}
		return nil
	}
}
