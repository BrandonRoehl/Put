import Foundation
import Testing

@testable import Put

struct ImageFileExporterTests {
	@Test func exporterReportsMissingSnapshotAndNoUsableImage() async throws {
		let (root, exporter) = try ImageExportFixtures.makeExporter()
		defer { try? FileManager.default.removeItem(at: root) }

		let missingSnapshot = try ImageExportFixtures.register(snapshot: nil)
		do {
			_ = try await exporter.exportImageFiles(for: missingSnapshot)
			Issue.record("Expected missing snapshot to throw")
		} catch let error as ImageFileExportError {
			#expect(error == .missingSnapshot)
		}

		let unusable = EmptypngSnapshot.make()
		let unusableRegister = try ImageExportFixtures.register(
			snapshot: unusable
		)
		do {
			_ = try await exporter.exportImageFiles(for: unusableRegister)
			Issue.record("Expected no usable image to throw")
		} catch let error as ImageFileExportError {
			#expect(error == .noUsableImage)
		}

		let textRegister = try ImageExportFixtures.register(
			kind: .text,
			snapshot: .plainText("Hello"),
			text: "Hello"
		)
		#expect(try await exporter.exportImageFiles(for: textRegister).isEmpty)
	}

	private enum EmptypngSnapshot {
		static func make() -> PasteboardSnapshot {
			PasteboardSnapshot(items: [
				PasteboardItemSnapshot(representations: [
					PasteboardRepresentationSnapshot(
						type: PasteboardTypeName.png,
						data: Data()
					)
				])
			])
		}
	}
}
