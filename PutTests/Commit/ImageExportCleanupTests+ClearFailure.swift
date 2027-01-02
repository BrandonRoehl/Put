import Foundation
import Testing

@testable import Put

private enum ImageExportClearError: Error, Equatable {
	case failed
}

extension ImageExportCleanupTests {
	@Test
	func failedClearKeepsExportsAndRegistersUntilRetrySucceeds() async throws {
		let (root, exporter) = try ImageExportFixtures.makeExporter()
		defer { try? FileManager.default.removeItem(at: root) }
		let store = try StorageFixtures.makeStore(
			imageExportMaintenance: exporter
		)
		try store.saveRegisterBin(
			.clipboardHistory(updatedAt: ImageExportFixtures.base)
		)
		let custom = try store.createRegisterBin(
			name: "Keep",
			color: .blue,
			at: ImageExportFixtures.base
		)
		let history = try ImageExportFixtures.register(
			snapshot: .init(items: [ImageExportFixtures.pngItem()])
		)
		try store.saveRegister(history)
		var customRegister = try ImageExportFixtures.register(
			snapshot: .init(items: [
				ImageExportFixtures.pngItem(ImageExportFixtures.tiffBytes)
			])
		)
		customRegister.registerBinID = custom.id
		try store.saveRegister(customRegister)
		let historyPlan = try #require(
			await CommitPlanner.plan(
				for: history,
				pasteImagesAsFiles: true,
				imageExporter: exporter
			)
		)
		let customPlan = try #require(
			await CommitPlanner.plan(
				for: customRegister,
				pasteImagesAsFiles: true,
				imageExporter: exporter
			)
		)
		let historyURL = try #require(
			historyPlan.pasteboardSnapshot.items.first?.firstFileURL
		)
		let customURL = try #require(
			customPlan.pasteboardSnapshot.items.first?.firstFileURL
		)
		#expect(FileManager.default.fileExists(atPath: historyURL.path))
		#expect(FileManager.default.fileExists(atPath: customURL.path))

		store.injectedSaveFailure = ImageExportClearError.failed
		#expect(throws: ImageExportClearError.failed) {
			try store.clearClipboardHistory()
		}

		#expect(try store.register(id: history.id) == history)
		#expect(try store.register(id: customRegister.id) == customRegister)
		#expect(FileManager.default.fileExists(atPath: historyURL.path))
		#expect(FileManager.default.fileExists(atPath: customURL.path))
		#expect(
			FileManager.default.fileExists(
				atPath: exporter.directoryURL(for: history.id).path
			)
		)

		#expect(try store.clearClipboardHistory() == 1)
		#expect(try store.register(id: history.id) == nil)
		#expect(try store.register(id: customRegister.id) == customRegister)
		#expect(!FileManager.default.fileExists(atPath: historyURL.path))
		#expect(
			!FileManager.default.fileExists(
				atPath: exporter.directoryURL(for: history.id).path
			)
		)
		#expect(FileManager.default.fileExists(atPath: customURL.path))
		#expect(
			FileManager.default.fileExists(
				atPath: exporter.directoryURL(for: customRegister.id).path
			)
		)
	}
}
