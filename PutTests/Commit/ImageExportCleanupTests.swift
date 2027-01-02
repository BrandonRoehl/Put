import Foundation
import Testing

@testable import Put

struct ImageExportCleanupTests {
	@Test func deleteAndClearRemoveExportFiles() async throws {
		let (root, exporter) = try ImageExportFixtures.makeExporter()
		defer { try? FileManager.default.removeItem(at: root) }
		let store = try StorageFixtures.makeStore(
			imageExportMaintenance: exporter
		)
		try store.saveRegisterBin(
			.clipboardHistory(updatedAt: ImageExportFixtures.base)
		)

		let first = try ImageExportFixtures.register(
			snapshot: .init(items: [ImageExportFixtures.pngItem()])
		)
		let second = try ImageExportFixtures.register(
			snapshot: .init(items: [
				ImageExportFixtures.pngItem(ImageExportFixtures.tiffBytes)
			])
		)
		try store.saveRegister(first)
		try store.saveRegister(second)
		let firstPlan = try #require(
			await CommitPlanner.plan(
				for: first,
				pasteImagesAsFiles: true,
				imageExporter: exporter
			)
		)
		let secondPlan = try #require(
			await CommitPlanner.plan(
				for: second,
				pasteImagesAsFiles: true,
				imageExporter: exporter
			)
		)
		let firstURL = try #require(
			firstPlan.pasteboardSnapshot.items.first?.firstFileURL
		)
		let secondURL = try #require(
			secondPlan.pasteboardSnapshot.items.first?.firstFileURL
		)
		#expect(FileManager.default.fileExists(atPath: firstURL.path))
		#expect(FileManager.default.fileExists(atPath: secondURL.path))

		try store.deleteRegister(id: first.id)
		#expect(!FileManager.default.fileExists(atPath: firstURL.path))
		#expect(
			!FileManager.default.fileExists(
				atPath: exporter.directoryURL(for: first.id).path
			)
		)
		#expect(FileManager.default.fileExists(atPath: secondURL.path))

		#expect(try store.clearClipboardHistory() == 1)
		#expect(!FileManager.default.fileExists(atPath: secondURL.path))
		#expect(
			!FileManager.default.fileExists(
				atPath: exporter.directoryURL(for: second.id).path
			)
		)
	}

	@Test func evictionRemovesExportFiles() async throws {
		let (root, exporter) = try ImageExportFixtures.makeExporter()
		defer { try? FileManager.default.removeItem(at: root) }
		let store = try StorageFixtures.makeStore(
			imageExportMaintenance: exporter
		)
		try store.saveRegisterBin(
			.clipboardHistory(updatedAt: ImageExportFixtures.base)
		)
		try store.setSetting("1", forKey: HistoryCapacity.settingKey)

		let first = try ImageExportFixtures.register(
			snapshot: .init(items: [ImageExportFixtures.pngItem()])
		)
		try store.saveRegister(first)
		let firstPlan = try #require(
			await CommitPlanner.plan(
				for: first,
				pasteImagesAsFiles: true,
				imageExporter: exporter
			)
		)
		let firstURL = try #require(
			firstPlan.pasteboardSnapshot.items.first?.firstFileURL
		)
		#expect(FileManager.default.fileExists(atPath: firstURL.path))

		let newerDate = ImageExportFixtures.base.addingTimeInterval(1)
		let second = RegisterSnapshot(
			id: UUID(),
			registerBinID: RegisterBinIdentifiers.clipboardHistory,
			kind: .image,
			snapshotPayload: try JSONEncoder().encode(
				PasteboardSnapshot(items: [ImageExportFixtures.pngItem()])
			),
			isSyncEligible: false,
			captureTime: newerDate,
			entryTime: newerDate,
			updatedAt: newerDate
		)
		try store.saveRegister(second)
		#expect(try store.register(id: first.id) == nil)
		#expect(try store.register(id: second.id) != nil)
		#expect(!FileManager.default.fileExists(atPath: firstURL.path))
		#expect(
			!FileManager.default.fileExists(
				atPath: exporter.directoryURL(for: first.id).path
			)
		)
	}

	@Test func inUsePasteboardFileIsNotRemovedUntilPasteboardReplaced()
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
		let register = try ImageExportFixtures.register(
			snapshot: .init(items: [ImageExportFixtures.pngItem()])
		)
		try store.saveRegister(register)
		let harness = try DirectPasteHarness(
			store: store,
			imageExporter: exporter,
			imageExportMaintenance: exporter
		)
		try store.setPasteImagesAsFiles(true)
		await harness.commit(register).value
		let snapshot = try #require(harness.pasteboard.writtenSnapshots.last)
		let exportedURL = try #require(snapshot.items.first?.firstFileURL)
		#expect(FileManager.default.fileExists(atPath: exportedURL.path))

		try store.deleteRegister(id: register.id)
		#expect(FileManager.default.fileExists(atPath: exportedURL.path))
		#expect(
			FileManager.default.fileExists(
				atPath: exporter.directoryURL(for: register.id).path
			)
		)

		let textRegister = try ImageExportFixtures.register(
			kind: .text,
			snapshot: .plainText("replacement"),
			text: "replacement"
		)
		await harness.commit(textRegister).value
		#expect(!FileManager.default.fileExists(atPath: exportedURL.path))
		#expect(
			!FileManager.default.fileExists(
				atPath: exporter.directoryURL(for: register.id).path
			)
		)
	}

	@Test func launchSweepRemovesOrphanExportsAndKeepsExistingRegisters()
		async throws
	{
		let (root, exporter) = try ImageExportFixtures.makeExporter()
		defer { try? FileManager.default.removeItem(at: root) }
		let kept = try ImageExportFixtures.register(
			snapshot: .init(items: [ImageExportFixtures.pngItem()])
		)
		let orphan = try ImageExportFixtures.register(
			snapshot: .init(items: [ImageExportFixtures.pngItem()])
		)

		let keptFiles = try await exporter.exportImageFiles(for: kept)
		let orphanFiles = try await exporter.exportImageFiles(for: orphan)
		let keptURL = try #require(keptFiles[0])
		let orphanURL = try #require(orphanFiles[0])
		#expect(FileManager.default.fileExists(atPath: keptURL.path))
		#expect(FileManager.default.fileExists(atPath: orphanURL.path))

		exporter.sweepOrphanExports(keeping: [kept.id])
		#expect(FileManager.default.fileExists(atPath: keptURL.path))
		#expect(!FileManager.default.fileExists(atPath: orphanURL.path))
		#expect(
			!FileManager.default.fileExists(
				atPath: exporter.directoryURL(for: orphan.id).path
			)
		)
	}
}
