import AppKit

/// App icon resolved off-main for SwiftUI rendering.
///
/// `@unchecked Sendable` invariant: the wrapped `NSImage` is immutable after
/// resolution. Source app lookup and tint drawing are serialized through
/// `SourceAppAppearanceResolver`, cache entries are lock-guarded, and consumers
/// only read the image for rendering. The icon is never resized or reconfigured.
nonisolated struct SendableSourceAppIcon: @unchecked Sendable {
	let image: NSImage
}
