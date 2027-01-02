import CoreGraphics
import Foundation
import ImageIO

nonisolated extension RegisterCardPresentationBuilder {
	static func decodeImage(
		_ data: Data?,
		maxPixelSize: Int = imageThumbnailMaxPixelSize
	) -> DecodedRegisterImage? {
		guard let data,
			let source = CGImageSourceCreateWithData(data as CFData, nil)
		else {
			return nil
		}
		let options: [CFString: Any] = [
			kCGImageSourceCreateThumbnailFromImageAlways: true,
			kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
			kCGImageSourceCreateThumbnailWithTransform: true,
		]
		if let image = CGImageSourceCreateThumbnailAtIndex(
			source,
			0,
			options as CFDictionary
		) {
			return DecodedRegisterImage(cgImage: image)
		}
		if let image = CGImageSourceCreateImageAtIndex(source, 0, nil) {
			return DecodedRegisterImage(cgImage: image)
		}
		return nil
	}

	/// Structured off-MainActor image decode for view-owned tasks. The caller
	/// remains responsible for cancelling its SwiftUI `.task(id:)` lifecycle.
	@concurrent
	static func decodeImageAsync(
		_ data: Data?,
		maxPixelSize: Int = imageThumbnailMaxPixelSize
	) async -> DecodedRegisterImage? {
		guard !Task.isCancelled else { return nil }
		let decoded = decodeImage(data, maxPixelSize: maxPixelSize)
		return Task.isCancelled ? nil : decoded
	}
}
