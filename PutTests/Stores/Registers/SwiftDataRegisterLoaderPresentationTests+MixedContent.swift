import AppKit
import CoreGraphics
import Foundation
import SwiftData
import Testing

@testable import Put

extension SwiftDataRegisterLoaderPresentationTests {
	@Test
	func
		parallelPresentationPreservesRichTextImageFileReferencesAndDuplicateSourceApps()
		async throws
	{
		let store = try makeStore()
		let richData = try #require(
			RichTextCodec.encode(
				NSAttributedString(string: "Hello rich"),
				type: .rtf
			)
		)
		let richSnapshot = PasteboardSnapshot(items: [
			PasteboardItemSnapshot(representations: [
				PasteboardRepresentationSnapshot(
					type: PasteboardTypeName.rtf,
					data: richData
				)
			])
		])
		let imageSnapshot = PasteboardSnapshot(items: [
			PasteboardItemSnapshot(representations: [
				PasteboardRepresentationSnapshot(
					type: PasteboardTypeName.png,
					data: Self.onePixelPNG()
				)
			])
		])
		let fileURL = URL(fileURLWithPath: "/tmp/missing-presentation.txt")
		let fileSnapshot = FileTestFixtures.snapshot(files: [fileURL])
		let fileMetadata = LocalRegisterMetadata(
			storageMode: .reference,
			files: [
				FileReferenceMetadata(
					itemIndex: 0,
					representationIndex: 0,
					elementIndex: 0,
					displayName: "missing-presentation.txt",
					originalPath: fileURL.path,
					kind: .securityScopedBookmark(Data("missing-bookmark".utf8))
				)
			]
		)
		let rich = RegisterSnapshot(
			id: UUID(),
			registerBinID: historyID,
			kind: .richText,
			text: "Hello rich",
			sourceAppBundleID: "com.apple.finder",
			sourceAppName: "Finder",
			snapshotPayload: try JSONEncoder().encode(richSnapshot),
			isSyncEligible: true,
			captureTime: base,
			entryTime: base,
			updatedAt: base
		)
		let image = RegisterSnapshot(
			id: UUID(),
			registerBinID: historyID,
			kind: .image,
			sourceAppBundleID: "com.apple.finder",
			sourceAppName: "Finder",
			snapshotPayload: try JSONEncoder().encode(imageSnapshot),
			isSyncEligible: false,
			captureTime: base.addingTimeInterval(1),
			entryTime: base.addingTimeInterval(1),
			updatedAt: base.addingTimeInterval(1)
		)
		let file = RegisterSnapshot(
			id: UUID(),
			registerBinID: historyID,
			kind: .files,
			text: "missing-presentation.txt",
			sourceAppBundleID: "com.example.missing",
			sourceAppName: "Missing App",
			snapshotPayload: try JSONEncoder().encode(fileSnapshot),
			localMetadataPayload: try JSONEncoder().encode(fileMetadata),
			isSyncEligible: false,
			captureTime: base.addingTimeInterval(2),
			entryTime: base.addingTimeInterval(2),
			updatedAt: base.addingTimeInterval(2)
		)
		let text = try saveText(
			"Plain duplicate app",
			time: 3,
			sourceAppBundleID: "com.apple.finder",
			sourceAppName: "Finder",
			in: store
		)
		for register in [rich, image, file] {
			try store.saveRegister(register)
		}
		let root = try FileTestFixtures.makeTempDirectory("PresentationFiles")
		let fileReferences = LocalFileReferenceService(
			bookmarks: FakeBookmarkProvider(),
			managed: ManagedFileStore(rootURL: root)
		)
		let loader = SwiftDataRegisterLoader(
			container: store.container,
			fileReferences: fileReferences
		)
		let ids = [rich.id, image.id, file.id, text.id]

		let loaded = try await loader.loadRegisters(ids: ids)

		#expect(loaded.map(\.snapshot.id) == ids)
		let loadedRich = loaded[0]
		#expect(loadedRich.presentation.metadata.template == .richText)
		#expect(
			(loadedRich.presentation.richText.map { String($0.characters) }
				?? "")
				.contains("Hello rich")
		)
		let loadedImage = loaded[1]
		#expect(loadedImage.presentation.metadata.template == .image)
		#expect(loadedImage.presentation.image != nil)
		let loadedFile = loaded[2]
		#expect(loadedFile.presentation.metadata.template == .files)
		#expect(loadedFile.presentation.metadata.hasMissingReference)
		#expect(
			loadedFile.presentation.missingReferences.map(\.displayName)
				== ["missing-presentation.txt"]
		)
		#expect(
			loadedFile.presentation.previewItems.contains { item in
				if case .file(let name, _, let isMissing, let index) = item {
					return name == "missing-presentation.txt" && isMissing
						&& index == 0
				}
				return false
			}
		)
		let loadedText = loaded[3]
		#expect(loadedText.presentation.metadata.kindLabel == "Text")
		#expect(
			loadedRich.presentation.sourceAppTint
				== loadedImage.presentation.sourceAppTint
		)
		#expect(
			loadedRich.presentation.sourceAppTint
				== loadedText.presentation.sourceAppTint
		)
		#expect(
			loadedRich.presentation.sourceAppIcon.image
				=== loadedImage.presentation.sourceAppIcon.image
		)
		#expect(
			loadedRich.presentation.sourceAppIcon.image
				=== loadedText.presentation.sourceAppIcon.image
		)
		#expect(
			loadedRich.presentation.sourceAppIcon.image.size.width > 0
				&& loadedRich.presentation.sourceAppIcon.image.size.height > 0
		)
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
