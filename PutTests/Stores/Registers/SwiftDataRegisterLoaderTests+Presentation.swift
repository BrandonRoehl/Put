import AppKit
import CoreGraphics
import Foundation
import SwiftData
import SwiftUI
import Testing

@testable import Put

extension SwiftDataRegisterLoaderTests {
	@Test func imageAndRichTextPresentationDecodingHappensOffMain() throws {
		let register = RegisterSnapshot(
			id: UUID(),
			registerBinID: historyID,
			kind: .image,
			snapshotPayload: try JSONEncoder().encode(
				PasteboardSnapshot(items: [
					PasteboardItemSnapshot(representations: [
						PasteboardRepresentationSnapshot(
							type: PasteboardTypeName.png,
							data: Self.onePixelPNG()

						)
					])
				])
			),
			captureTime: base,
			entryTime: base
		)
		let loaded = RegisterCardPresentationBuilder.make(
			register: register,
			missingReferences: []
		)
		#expect(loaded.presentation.image != nil)
		#expect(loaded.presentation.metadata.template == .image)

		let richData = try #require(
			RichTextCodec.encode(
				NSAttributedString(string: "Hello rich"),
				type: .rtf
			)
		)
		let rich = RegisterSnapshot(
			id: UUID(),
			registerBinID: historyID,
			kind: .richText,
			snapshotPayload: try JSONEncoder().encode(
				PasteboardSnapshot(items: [
					PasteboardItemSnapshot(representations: [
						PasteboardRepresentationSnapshot(
							type: PasteboardTypeName.rtf,
							data: richData
						)
					])
				])
			),
			captureTime: base,
			entryTime: base
		)
		let loadedRich = RegisterCardPresentationBuilder.make(
			register: rich,
			missingReferences: []
		)
		#expect(loadedRich.presentation.richText != nil)
		let richString =
			loadedRich.presentation.richText.map { String($0.characters) } ?? ""
		#expect(richString.contains("Hello"))
	}

	private static func onePixelPNG() -> Data {
		let width = 1
		let height = 1
		let context = CGContext(
			data: nil,
			width: width,
			height: height,
			bitsPerComponent: 8,
			bytesPerRow: width * 4,
			space: CGColorSpaceCreateDeviceRGB(),
			bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
		)!
		context.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1))
		context.fill(CGRect(x: 0, y: 0, width: width, height: height))
		let image = context.makeImage()!
		let rep = NSBitmapImageRep(cgImage: image)
		return rep.representation(using: .png, properties: [:])!
	}
}
