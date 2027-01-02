import Foundation
import Testing

@testable import Put

extension ImageExportCommitTests {
	@Test func settingPersistedByModelIsReadAtCommitTime() async throws {
		let (root, exporter) = try ImageExportFixtures.makeExporter()
		defer { try? FileManager.default.removeItem(at: root) }
		let harness = try DirectPasteHarness(
			imageExporter: exporter,
			imageExportMaintenance: exporter
		)
		let model = GeneralSettingsFixtures.makeModel(store: harness.store)
		#expect(!model.pasteImagesAsFiles)
		let projectionBaseline = try harness.store.projectionSnapshot()

		let snapshot = PasteboardSnapshot(items: [ImageExportFixtures.pngItem()]
		)
		let register = try ImageExportFixtures.register(snapshot: snapshot)

		await harness.commit(register).value
		#expect(harness.pasteboard.writtenSnapshots.last == snapshot)
		#expect(
			!FileManager.default.fileExists(
				atPath: exporter.directoryURL(for: register.id).path
			)
		)

		model.setPasteImagesAsFiles(true)
		#expect(try harness.store.pasteImagesAsFiles())
		#expect(try harness.store.projectionSnapshot() == projectionBaseline)
		await harness.commit(register).value
		let exportedSnapshot = try #require(
			harness.pasteboard.writtenSnapshots.last
		)
		let exportedURL = try #require(
			exportedSnapshot.items.first?.firstFileURL
		)
		#expect(
			exportedSnapshot.items.first?.representations.map(\.type) == [
				PasteboardTypeName.png, PasteboardTypeName.fileURL,
			]
		)
		#expect(
			try Data(contentsOf: exportedURL) == ImageExportFixtures.pngBytes
		)

		model.setPasteImagesAsFiles(false)
		await harness.commit(register).value
		#expect(harness.pasteboard.writtenSnapshots.last == snapshot)
	}

	@Test func exporterRunsOffMainActorAndCancellationStopsPlanWithoutFallback()
		async throws
	{
		let snapshot = PasteboardSnapshot(items: [ImageExportFixtures.pngItem()]
		)
		let register = try ImageExportFixtures.register(snapshot: snapshot)
		let fake = FakeImageFileExporter(
			result: .success([0: URL(fileURLWithPath: "/tmp/fake.png")])
		)
		_ = await CommitPlanner.plan(
			for: register,
			pasteImagesAsFiles: true,
			imageExporter: fake
		)
		#expect(fake.entryMainThreadFlags == [false])

		let gated = GatedImageFileExporter()
		let task = Task {
			await CommitPlanner.plan(
				for: register,
				pasteImagesAsFiles: true,
				imageExporter: gated
			)
		}
		await gated.waitForRequest()
		task.cancel()
		gated.finish(with: [0: URL(fileURLWithPath: "/tmp/cancelled.png")])
		#expect(await task.value == nil)
	}

	@Test func exportsAreDerivedCacheNotPersistedProjectedOrCounted()
		async throws
	{
		let (root, exporter) = try ImageExportFixtures.makeExporter()
		defer { try? FileManager.default.removeItem(at: root) }
		let store = try StorageFixtures.makeStore(
			imageExportMaintenance: exporter
		)
		try store.saveRegisterBin(
			.clipboardHistory(updatedAt: ImageExportFixtures.base)
		)
		let snapshot = PasteboardSnapshot(items: [ImageExportFixtures.pngItem()]
		)
		let register = try ImageExportFixtures.register(snapshot: snapshot)
		try store.saveRegister(register)
		let saved = try #require(try store.register(id: register.id))
		let persistedBytes = saved.persistedByteCount

		let plan = try #require(
			await CommitPlanner.plan(
				for: saved,
				pasteImagesAsFiles: true,
				imageExporter: exporter
			)
		)
		let exportedURL = try #require(
			plan.pasteboardSnapshot.items.first?.firstFileURL
		)
		#expect(exportedURL.path.hasPrefix(root.path))
		#expect(
			try Data(contentsOf: exportedURL) == ImageExportFixtures.pngBytes
		)

		let reloaded = try #require(try store.register(id: register.id))
		#expect(reloaded == saved)
		#expect(reloaded.persistedByteCount == persistedBytes)
		#expect(reloaded.capturedSnapshot?.containsFileReferences == false)
		#expect(try store.projectionSnapshot().registers.isEmpty)
	}
}
