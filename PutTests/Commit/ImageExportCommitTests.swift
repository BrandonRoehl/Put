import Foundation
import Testing

@testable import Put

struct ImageExportCommitTests {
	@Test func settingOffProducesByteForByteUnchangedSnapshotAndSkipsExporter()
		async throws
	{
		let snapshot = PasteboardSnapshot(items: [
			ImageExportFixtures.pngItem(),
			ImageExportFixtures.item([
				(PasteboardTypeName.jpeg, ImageExportFixtures.jpegBytes)
			]),
		])
		let register = try ImageExportFixtures.register(snapshot: snapshot)
		let fake = FakeImageFileExporter(
			result: .success([0: URL(fileURLWithPath: "/tmp/never-used.png")])
		)

		let plan = try #require(
			await CommitPlanner.plan(
				for: register,
				pasteImagesAsFiles: false,
				imageExporter: fake
			)
		)
		#expect(plan.pasteboardSnapshot == snapshot)
		// JSON object key order is unspecified unless explicitly sorted.
		let encoder = JSONEncoder()
		encoder.outputFormatting = .sortedKeys
		#expect(
			try encoder.encode(plan.pasteboardSnapshot)
				== encoder.encode(snapshot)
		)
		#expect(fake.callCount == 0)

		let defaultPlan = try #require(await CommitPlanner.plan(for: register))
		#expect(defaultPlan.pasteboardSnapshot == snapshot)
	}

	@Test func nonImageRegistersStayUnchangedWhenSettingIsOn() async throws {
		let fake = FakeImageFileExporter(
			result: .success([0: URL(fileURLWithPath: "/tmp/never-used.png")])
		)
		let textRegister = try ImageExportFixtures.register(
			kind: .text,
			snapshot: .plainText("Hello"),
			text: "Hello"
		)
		let fileRegister = try ImageExportFixtures.register(
			kind: .files,
			snapshot: FileTestFixtures.snapshot(files: [
				URL(fileURLWithPath: "/tmp/a.pdf")
			])
		)

		for register in [textRegister, fileRegister] {
			let original = try #require(register.capturedSnapshot)
			let plan = try #require(
				await CommitPlanner.plan(
					for: register,
					pasteImagesAsFiles: true,
					imageExporter: fake
				)
			)
			#expect(plan.pasteboardSnapshot == original)
		}
		#expect(fake.callCount == 0)
	}

	@Test func exportFailureAndNoUsableImageFallBackToOriginalSnapshot()
		async throws
	{
		let snapshot = PasteboardSnapshot(items: [ImageExportFixtures.pngItem()]
		)
		let register = try ImageExportFixtures.register(snapshot: snapshot)

		let throwing = FakeImageFileExporter(
			result: .failure(FakeImageExportError())
		)
		let failedPlan = try #require(
			await CommitPlanner.plan(
				for: register,
				pasteImagesAsFiles: true,
				imageExporter: throwing
			)
		)
		#expect(failedPlan.pasteboardSnapshot == snapshot)
		#expect(throwing.callCount == 1)

		let empty = FakeImageFileExporter(result: .success([:]))
		let emptyPlan = try #require(
			await CommitPlanner.plan(
				for: register,
				pasteImagesAsFiles: true,
				imageExporter: empty
			)
		)
		#expect(emptyPlan.pasteboardSnapshot == snapshot)
		#expect(empty.callCount == 1)

		let (root, exporter) = try ImageExportFixtures.makeExporter()
		defer { try? FileManager.default.removeItem(at: root) }
		let unusableSnapshot = PasteboardSnapshot(items: [
			PasteboardItemSnapshot(representations: [
				PasteboardRepresentationSnapshot(
					type: PasteboardTypeName.png,
					data: Data()
				)
			])
		])
		let unusableRegister = try ImageExportFixtures.register(
			snapshot: unusableSnapshot
		)
		let fallbackPlan = try #require(
			await CommitPlanner.plan(
				for: unusableRegister,
				pasteImagesAsFiles: true,
				imageExporter: exporter
			)
		)
		#expect(fallbackPlan.pasteboardSnapshot == unusableSnapshot)
	}
}
