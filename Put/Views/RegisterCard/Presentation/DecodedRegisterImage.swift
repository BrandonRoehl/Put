import CoreGraphics

/// Decoded bitmap ready for SwiftUI rendering without doing image I/O in a view body.
///
/// `@unchecked Sendable` invariant: `CGImage` is immutable after creation and is
/// only read for rendering.
nonisolated struct DecodedRegisterImage: @unchecked Sendable {
	let cgImage: CGImage
}
