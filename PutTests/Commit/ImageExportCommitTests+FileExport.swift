import Foundation
import Testing

@testable import Put

extension ImageExportCommitTests {
	@Test
	func settingOnAppendsOneFileURLPerImageItemPreservingOrderAndMixedItems()
		async throws
	{
		let (root, exporter) = try ImageExportFixtures.makeExporter()
		defer { try? FileManager.default.removeItem(at: root) }

		let firstItem = ImageExportFixtures.item([
			(PasteboardTypeName.tiff, ImageExportFixtures.tiffBytes),
			(PasteboardTypeName.png, ImageExportFixtures.pngBytes),
		])
		let textItem = ImageExportFixtures.item([
			(PasteboardTypeName.utf8PlainText, Data("caption".utf8))
		])
		let secondImageItem = ImageExportFixtures.item([
			(PasteboardTypeName.jpeg, ImageExportFixtures.jpegBytes),
			("public.heic", ImageExportFixtures.heicBytes),
		])
		let fileItem = ImageExportFixtures.item([
			(PasteboardTypeName.fileURL, Data("file:///tmp/other.pdf".utf8))
		])
		let snapshot = PasteboardSnapshot(items: [
			firstItem, textItem, secondImageItem, fileItem,
		])
		let register = try ImageExportFixtures.register(snapshot: snapshot)

		let plan = try #require(
			await CommitPlanner.plan(
				for: register,
				pasteImagesAsFiles: true,
				imageExporter: exporter
			)
		)
		let items = plan.pasteboardSnapshot.items
		#expect(items.count == 4)

		let firstURL = exporter.fileURL(
			for: register.id,
			itemIndex: 0,
			fileExtension: "png"
		)
		let secondURL = exporter.fileURL(
			for: register.id,
			itemIndex: 2,
			fileExtension: "jpeg"
		)
		#expect(
			items[0].representations
				== firstItem.representations + [
					PasteboardRepresentationSnapshot(
						type: PasteboardTypeName.fileURL,
						data: Data(firstURL.absoluteString.utf8)
					)
				]
		)
		#expect(items[1] == textItem)
		#expect(
			items[2].representations
				== secondImageItem.representations + [
					PasteboardRepresentationSnapshot(
						type: PasteboardTypeName.fileURL,
						data: Data(secondURL.absoluteString.utf8)
					)
				]
		)
		#expect(items[3] == fileItem)
		#expect(items[0].fileURLs == [firstURL])
		#expect(items[2].fileURLs == [secondURL])
		#expect(items[1].fileURLs.isEmpty)
		#expect(items[3].fileURLs == [URL(fileURLWithPath: "/tmp/other.pdf")])
		#expect(try Data(contentsOf: firstURL) == ImageExportFixtures.pngBytes)
		#expect(
			try Data(contentsOf: secondURL) == ImageExportFixtures.jpegBytes
		)
		#expect(
			items[0].representations.dropLast().map(\.type)
				== firstItem.representations.map(\.type)
		)
	}

	@Test
	func plainTextModeFallbackKeepsFileURLForImageOnlyButNotMixedProjection()
		async throws
	{
		let (root, exporter) = try ImageExportFixtures.makeExporter()
		defer { try? FileManager.default.removeItem(at: root) }

		let imageOnly = PasteboardSnapshot(items: [
			ImageExportFixtures.pngItem()
		])
		let imageRegister = try ImageExportFixtures.register(
			snapshot: imageOnly
		)
		let fallback = try #require(
			await CommitPlanner.plan(
				for: imageRegister,
				plainTextOnly: true,
				pasteImagesAsFiles: true,
				imageExporter: exporter
			)
		)
		#expect(!fallback.isPlainTextOnly)
		#expect(fallback.pasteboardSnapshot.items.count == 1)
		#expect(
			fallback.pasteboardSnapshot.items[0].representations.map(\.type)
				== [PasteboardTypeName.png, PasteboardTypeName.fileURL]
		)
		let fileURL = try #require(
			fallback.pasteboardSnapshot.items[0].firstFileURL
		)
		#expect(try Data(contentsOf: fileURL) == ImageExportFixtures.pngBytes)

		let mixed = PasteboardSnapshot(items: [
			ImageExportFixtures.pngItem(),
			ImageExportFixtures.item([
				(PasteboardTypeName.utf8PlainText, Data("caption".utf8))
			]),
		])
		let mixedRegister = try ImageExportFixtures.register(snapshot: mixed)
		let fake = FakeImageFileExporter(
			result: .success([0: URL(fileURLWithPath: "/tmp/never-used.png")])
		)
		let projected = try #require(
			await CommitPlanner.plan(
				for: mixedRegister,
				plainTextOnly: true,
				pasteImagesAsFiles: true,
				imageExporter: fake
			)
		)
		#expect(projected.isPlainTextOnly)
		#expect(projected.pasteboardSnapshot == .plainText("caption"))
		#expect(fake.callCount == 0)
	}
}
