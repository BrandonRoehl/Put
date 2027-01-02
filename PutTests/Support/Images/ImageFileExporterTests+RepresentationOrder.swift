import Foundation
import Testing

@testable import Put

extension ImageFileExporterTests {
	@Test func primaryRepresentationOrderAndExtensionsAreDeterministic()
		async throws
	{
		let (root, exporter) = try ImageExportFixtures.makeExporter()
		defer { try? FileManager.default.removeItem(at: root) }

		let cases:
			[(reps: [(String, Data)], expectedExt: String, expectedBytes: Data)] =
				[
					(
						[
							(
								PasteboardTypeName.tiff,
								ImageExportFixtures.tiffBytes
							),
							(
								PasteboardTypeName.jpeg,
								ImageExportFixtures.jpegBytes
							),
							(
								PasteboardTypeName.png,
								ImageExportFixtures.pngBytes
							),
						],
						"png",
						ImageExportFixtures.pngBytes
					),
					(
						[
							(
								PasteboardTypeName.tiff,
								ImageExportFixtures.tiffBytes
							),
							(
								PasteboardTypeName.jpeg,
								ImageExportFixtures.jpegBytes
							),
						],
						"jpeg",
						ImageExportFixtures.jpegBytes
					),
					(
						[
							(
								PasteboardTypeName.tiff,
								ImageExportFixtures.tiffBytes
							),
							("public.heic", ImageExportFixtures.heicBytes),
						],
						"heic",
						ImageExportFixtures.heicBytes
					),
					(
						[
							(
								PasteboardTypeName.tiff,
								ImageExportFixtures.tiffBytes
							),
							("public.heif", ImageExportFixtures.heifBytes),
						],
						"heif",
						ImageExportFixtures.heifBytes
					),
					(
						[
							(
								"org.webmproject.webp",
								Data([0x52, 0x49, 0x46, 0x46])
							),
							("public.image", Data([1, 2, 3])),
						],
						"webp",
						Data([0x52, 0x49, 0x46, 0x46])
					),
					(
						[
							("public.gif", Data([0x47, 0x49, 0x46])),
							(
								"org.webmproject.webp",
								Data([0x52, 0x49, 0x46, 0x46])
							),
						],
						"gif",
						Data([0x47, 0x49, 0x46])
					),
					(
						[
							(
								PasteboardTypeName.tiff,
								ImageExportFixtures.tiffBytes
							)
						],
						"tiff",
						ImageExportFixtures.tiffBytes
					),
					(
						[
							(
								PasteboardTypeName.utf8PlainText,
								Data("not image".utf8)
							), ("public.image", Data([1, 2, 3])),
						],
						"png",
						Data([1, 2, 3])
					),
				]

		for testCase in cases {
			let snapshot = PasteboardSnapshot(
				items: [ImageExportFixtures.item(testCase.reps)]
			)
			let register = try ImageExportFixtures.register(snapshot: snapshot)
			let exported = try await exporter.exportImageFiles(for: register)
			let url = try #require(exported[0])
			#expect(url.lastPathComponent == "0.\(testCase.expectedExt)")
			#expect(
				url.deletingLastPathComponent().lastPathComponent
					== register.id.uuidString
			)
			#expect(try Data(contentsOf: url) == testCase.expectedBytes)
		}
	}
}
