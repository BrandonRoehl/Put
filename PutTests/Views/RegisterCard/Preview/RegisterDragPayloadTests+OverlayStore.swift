import CoreTransferable
import Foundation
import Testing
import UniformTypeIdentifiers

@testable import Put

extension RegisterDragPayloadTests {
	@Test func overlayStoreSuppliesImageExporterToLoadedCardDragPayload()
		async throws
	{
		let (root, exporter) = try ImageExportFixtures.makeExporter()
		defer { try? FileManager.default.removeItem(at: root) }
		let image = try ImageExportFixtures.register(
			snapshot: .init(items: [ImageExportFixtures.pngItem()])
		)
		let text = try ImageExportFixtures.register(
			kind: .text,
			snapshot: .plainText("Hello"),
			text: "Hello"
		)
		let loaded: [UUID: LoadedRegister] = Dictionary(
			uniqueKeysWithValues: [image, text].map { register in
				(
					register.id,
					RegisterCardPresentationBuilder.make(
						register: register,
						missingReferences: []
					)
				)
			}
		)
		let loader = FakeRegisterLoader(
			active: [
				RegisterSummary(id: image.id), RegisterSummary(id: text.id),
			],
			loaded: loaded
		)
		let overlay = OverlayStore(loader: loader, imageExporter: exporter)
		overlay.markPresented()
		await overlay.waitForPendingSummaryLoad()
		await overlay.setVisibleRange(0..<2)

		let imageRegister = try #require(
			overlay.loadedRegister(for: image.id)?.snapshot
		)
		let imagePayload = overlay.dragPayload(for: imageRegister)
		let urls = try await imagePayload.exportedImageFileURLs()
		#expect(urls.count == 1)
		#expect(
			urls[0].path
				== exporter.fileURL(
					for: image.id,
					itemIndex: 0,
					fileExtension: "png"
				).path
		)
		#expect(FileManager.default.fileExists(atPath: urls[0].path))

		let textRegister = try #require(
			overlay.loadedRegister(for: text.id)?.snapshot
		)
		let textPayload = overlay.dragPayload(for: textRegister)
		#expect(try await textPayload.exportedImageFileURLs().isEmpty)
	}
}
