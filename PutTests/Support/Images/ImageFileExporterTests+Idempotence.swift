import Foundation
import Testing

@testable import Put

extension ImageFileExporterTests {
	@Test
	func
		writesExactBytesAtDeterministicPathsAndIsIdempotentRepairingDamagedFiles()
		async throws
	{
		let (root, exporter) = try ImageExportFixtures.makeExporter()
		defer { try? FileManager.default.removeItem(at: root) }
		let snapshot = PasteboardSnapshot(items: [
			ImageExportFixtures.pngItem(),
			ImageExportFixtures.item([
				(PasteboardTypeName.jpeg, ImageExportFixtures.jpegBytes)
			]),
		])
		let register = try ImageExportFixtures.register(snapshot: snapshot)

		let first = try await exporter.exportImageFiles(for: register)
		let pngURL = try #require(first[0])
		let jpegURL = try #require(first[1])
		#expect(
			pngURL.path
				== exporter.fileURL(
					for: register.id,
					itemIndex: 0,
					fileExtension: "png"
				).path
		)
		#expect(
			jpegURL.path
				== exporter.fileURL(
					for: register.id,
					itemIndex: 1,
					fileExtension: "jpeg"
				).path
		)
		#expect(try Data(contentsOf: pngURL) == ImageExportFixtures.pngBytes)
		#expect(try Data(contentsOf: jpegURL) == ImageExportFixtures.jpegBytes)

		// A second export of the unchanged Register reuses the existing files.
		let oldDate = Date(timeIntervalSince1970: 1_234)
		try FileManager.default.setAttributes(
			[.modificationDate: oldDate],
			ofItemAtPath: pngURL.path
		)
		let second = try await exporter.exportImageFiles(for: register)
		#expect(second == first)
		let attributes = try FileManager.default.attributesOfItem(
			atPath: pngURL.path
		)
		let modificationDate = try #require(
			attributes[.modificationDate] as? Date
		)
		#expect(abs(modificationDate.timeIntervalSince(oldDate)) < 0.001)

		// A damaged file is recreated with the exact bytes.
		try Data("damaged".utf8).write(to: pngURL)
		let repaired = try await exporter.exportImageFiles(for: register)
		#expect(repaired == first)
		#expect(try Data(contentsOf: pngURL) == ImageExportFixtures.pngBytes)

		// A missing file is recreated on demand at the same deterministic path.
		try FileManager.default.removeItem(at: jpegURL)
		let recreated = try await exporter.exportImageFiles(for: register)
		#expect(recreated == first)
		#expect(try Data(contentsOf: jpegURL) == ImageExportFixtures.jpegBytes)
	}
}
