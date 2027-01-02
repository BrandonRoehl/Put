import CoreTransferable
import Foundation
import Testing
import UniformTypeIdentifiers

@testable import Put

extension RegisterDragPayloadTests {
	@Test
	func
		imageCardExposesFileURLRepresentationThroughExporterAndRetainsInternalPayload()
		async throws
	{
		let (root, exporter) = try ImageExportFixtures.makeExporter()
		defer { try? FileManager.default.removeItem(at: root) }
		let snapshot = PasteboardSnapshot(items: [ImageExportFixtures.pngItem()]
		)
		let register = try ImageExportFixtures.register(snapshot: snapshot)
		let payload = RegisterDragPayload(
			register: register,
			imageExporter: exporter
		)

		#expect(payload.supportsExternalFile)

		let provider = NSItemProvider()
		provider.register(payload)
		let types = provider.registeredTypeIdentifiers
		#expect(types.contains(UTType.putDragPayload.identifier))
		#expect(types.contains(UTType.fileURL.identifier))

		let decoded = try await loadInternalPayload(from: provider)
		guard case .register(let registerID) = decoded.kind else {
			Issue.record("Expected internal Register drag payload")
			return
		}
		#expect(registerID == register.id)
		guard case .register(let internalID) = payload.internalPayload.kind
		else {
			Issue.record("Expected internal Register drag payload")
			return
		}
		#expect(internalID == register.id)

		let deterministicURL = try #require(
			try await payload.exportedImageFileURLs().first
		)
		let expectedURL = exporter.fileURL(
			for: register.id,
			itemIndex: 0,
			fileExtension: "png"
		)
		#expect(deterministicURL.path == expectedURL.path)
		#expect(FileManager.default.fileExists(atPath: deterministicURL.path))
		#expect(
			try Data(contentsOf: deterministicURL)
				== ImageExportFixtures.pngBytes
		)

		let exported = try await loadFileURLFile(from: provider)
		#expect(exported.name == "0.png")
		#expect(exported.data == ImageExportFixtures.pngBytes)
	}

	@Test func multiImageCardExposesEveryDeterministicExportedFileInItemOrder()
		async throws
	{
		let (root, exporter) = try ImageExportFixtures.makeExporter()
		defer { try? FileManager.default.removeItem(at: root) }
		let snapshot = PasteboardSnapshot(items: [
			ImageExportFixtures.pngItem(),
			ImageExportFixtures.item([
				(PasteboardTypeName.utf8PlainText, Data("caption".utf8))
			]),
			ImageExportFixtures.item([
				(PasteboardTypeName.jpeg, ImageExportFixtures.jpegBytes)
			]),
		])
		let register = try ImageExportFixtures.register(snapshot: snapshot)
		let payload = RegisterDragPayload(
			register: register,
			imageExporter: exporter
		)

		let urls = try await payload.exportedImageFileURLs()
		#expect(urls.count == 2)
		#expect(
			urls[0].path
				== exporter.fileURL(
					for: register.id,
					itemIndex: 0,
					fileExtension: "png"
				).path
		)
		#expect(
			urls[1].path
				== exporter.fileURL(
					for: register.id,
					itemIndex: 2,
					fileExtension: "jpeg"
				).path
		)
		#expect(try Data(contentsOf: urls[0]) == ImageExportFixtures.pngBytes)
		#expect(try Data(contentsOf: urls[1]) == ImageExportFixtures.jpegBytes)

		let provider = NSItemProvider()
		provider.register(payload)
		let exported = try await loadFileURLFile(from: provider)
		#expect(exported.name == "0.png")
		#expect(exported.data == ImageExportFixtures.pngBytes)
	}

	@Test
	func repeatedDragExportReusesDeterministicFileWithoutCreatingDuplicates()
		async throws
	{
		let (root, exporter) = try ImageExportFixtures.makeExporter()
		defer { try? FileManager.default.removeItem(at: root) }
		let snapshot = PasteboardSnapshot(items: [ImageExportFixtures.pngItem()]
		)
		let register = try ImageExportFixtures.register(snapshot: snapshot)

		let firstPayload = RegisterDragPayload(
			register: register,
			imageExporter: exporter
		)
		let secondPayload = RegisterDragPayload(
			register: register,
			imageExporter: exporter
		)

		let firstURL = try #require(
			try await firstPayload.exportedImageFileURLs().first
		)
		let secondURL = try #require(
			try await secondPayload.exportedImageFileURLs().first
		)
		#expect(
			firstURL.standardizedFileURL.path
				== secondURL.standardizedFileURL.path
		)

		let directory = exporter.directoryURL(for: register.id)
		let entries = try FileManager.default.contentsOfDirectory(
			at: directory,
			includingPropertiesForKeys: nil
		)
		#expect(entries.map(\.lastPathComponent) == ["0.png"])
		#expect(try Data(contentsOf: firstURL) == ImageExportFixtures.pngBytes)

		let provider = NSItemProvider()
		provider.register(firstPayload)
		let exported = try await loadFileURLFile(from: provider)
		#expect(exported.name == "0.png")
		#expect(exported.data == ImageExportFixtures.pngBytes)
		#expect(
			try FileManager.default.contentsOfDirectory(
				at: directory,
				includingPropertiesForKeys: nil
			).map(\.lastPathComponent) == ["0.png"]
		)

		try FileManager.default.removeItem(at: firstURL)
		let repairedURL = try #require(
			try await RegisterDragPayload(
				register: register,
				imageExporter: exporter
			)
			.exportedImageFileURLs()
			.first
		)
		#expect(
			repairedURL.standardizedFileURL.path
				== firstURL.standardizedFileURL.path
		)
		#expect(
			try Data(contentsOf: repairedURL) == ImageExportFixtures.pngBytes
		)
		let repairedEntries = try FileManager.default.contentsOfDirectory(
			at: directory,
			includingPropertiesForKeys: nil
		)
		#expect(repairedEntries.map(\.lastPathComponent) == ["0.png"])
	}
}
