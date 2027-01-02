import AppKit
import Foundation
import Testing

@testable import Put

extension CardMetadataTests {
	@Test func fileAndImageMetadataApplyCountsLabelsSymbolsAndTemplates() throws
	{
		let singleFile = try register(
			kind: .files,
			items: [
				PasteboardItemSnapshot(representations: [
					rep(PasteboardTypeName.fileURL, "file:///tmp/report.pdf")
				])
			],
			text: "/tmp/report.pdf"
		)
		let file = RegisterCardMetadata.make(for: singleFile)
		#expect(file.kindLabel == "File")
		#expect(file.symbolName == "text.rectangle.page")
		#expect(file.template == .files)
		#expect(file.footerText == "1 file")

		let singleZip = try register(
			kind: .files,
			items: [
				PasteboardItemSnapshot(representations: [
					rep(PasteboardTypeName.fileURL, "file:///tmp/bundle.zip")
				])
			],
			text: "/tmp/bundle.zip"
		)
		#expect(
			RegisterCardMetadata.make(for: singleZip).symbolName
				== "zipper.page"
		)

		let multipleFiles = try register(
			kind: .files,
			items: [
				PasteboardItemSnapshot(representations: [
					rep(PasteboardTypeName.fileURL, "file:///tmp/a.txt")
				]),
				PasteboardItemSnapshot(representations: [
					rep(PasteboardTypeName.fileURL, "file:///tmp/b.zip")
				]),
			],
			text: "/tmp/a.txt\n/tmp/b.zip"
		)
		let files = RegisterCardMetadata.make(for: multipleFiles)
		#expect(files.kindLabel == "Files")
		#expect(files.symbolName == "book.pages")
		#expect(files.template == .files)
		#expect(files.footerText == "2 files")

		let singleImage = try register(
			kind: .image,
			items: [
				PasteboardItemSnapshot(representations: [
					rep(PasteboardTypeName.png, "png")
				])
			],
			text: nil
		)
		let image = RegisterCardMetadata.make(for: singleImage)
		#expect(image.kindLabel == "Image")
		#expect(image.symbolName == "photo")
		#expect(image.template == .image)
		#expect(image.footerText == "1 image")

		let multipleImages = try register(
			kind: .image,
			items: [
				PasteboardItemSnapshot(representations: [
					rep(PasteboardTypeName.png, "a")
				]),
				PasteboardItemSnapshot(representations: [
					rep(PasteboardTypeName.tiff, "b")
				]),
			],
			text: nil
		)
		let images = RegisterCardMetadata.make(for: multipleImages)
		#expect(images.kindLabel == "Image")
		#expect(images.footerText == "2 images")
	}

	@Test func missingReferenceHookAndPlainTextGlyphAreExposedInMetadata()
		throws
	{
		let file = try register(
			kind: .files,
			items: [
				PasteboardItemSnapshot(representations: [
					rep(PasteboardTypeName.fileURL, "file:///tmp/gone.pdf")
				])
			],
			text: "/tmp/gone.pdf"
		)
		let missing = RegisterCardMetadata.make(
			for: file,
			plainTextModifierGlyph: "character.text.justify",
			missingFileNames: ["gone.pdf"]
		)
		#expect(missing.kindLabel == "Missing File")
		#expect(missing.symbolName == "questionmark.text.page")
		#expect(missing.plainTextModifierGlyph == "character.text.justify")
		#expect(missing.footerText == "1 file")
	}
}
