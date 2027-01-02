import CoreTransferable
import Foundation
import Testing
import UniformTypeIdentifiers

@testable import Put

extension RegisterDragPayloadTests {
	@Test func exportFailureDegradesWithoutCrashingAndKeepsInternalPayload()
		async throws
	{
		let snapshot = PasteboardSnapshot(items: [ImageExportFixtures.pngItem()]
		)
		let register = try ImageExportFixtures.register(snapshot: snapshot)
		let throwing = FakeImageFileExporter(
			result: .failure(FakeImageExportError())
		)
		let failedPayload = RegisterDragPayload(
			register: register,
			imageExporter: throwing
		)

		let provider = NSItemProvider()
		provider.register(failedPayload)
		let decoded = try await loadInternalPayload(from: provider)
		guard case .register(let registerID) = decoded.kind else {
			Issue.record("Expected internal Register drag payload")
			return
		}
		#expect(registerID == register.id)

		await #expect(throws: FakeImageExportError.self) {
			_ = try await failedPayload.exportedImageFileURLs()
		}
		await #expect(throws: (any Error).self) {
			_ = try await loadFileURLFile(from: provider)
		}
		#expect(throwing.callCount == 2)

		let empty = FakeImageFileExporter(result: .success([:]))
		let emptyPayload = RegisterDragPayload(
			register: register,
			imageExporter: empty
		)
		#expect(try await emptyPayload.exportedImageFileURLs().isEmpty)
		let emptyProvider = NSItemProvider()
		emptyProvider.register(emptyPayload)
		await #expect(throws: (any Error).self) {
			_ = try await loadFileURLFile(from: emptyProvider)
		}

		let missingFile = FakeImageFileExporter(
			result: .success([
				0: URL(fileURLWithPath: "/tmp/put-drag-missing.png")
			])
		)
		let missingPayload = RegisterDragPayload(
			register: register,
			imageExporter: missingFile
		)
		#expect(try await missingPayload.exportedImageFileURLs().count == 1)
		let missingProvider = NSItemProvider()
		missingProvider.register(missingPayload)
		await #expect(throws: (any Error).self) {
			_ = try await loadFileURLFile(from: missingProvider)
		}
	}

	@Test func dragExportRunsOffMainActorAndCancellationDiscardsStaleWork()
		async throws
	{
		let pngURL = URL(fileURLWithPath: "/tmp/put-drag-test.png")
		let fake = FakeImageFileExporter(result: .success([0: pngURL]))
		let register = try ImageExportFixtures.register(
			snapshot: .init(items: [ImageExportFixtures.pngItem()])
		)
		let payload = RegisterDragPayload(
			register: register,
			imageExporter: fake
		)
		_ = try await payload.exportedImageFileURLs()
		#expect(fake.entryMainThreadFlags == [false])

		let beforeEntryFake = FakeImageFileExporter(
			result: .success([0: pngURL])
		)
		let beforeEntryPayload = RegisterDragPayload(
			register: register,
			imageExporter: beforeEntryFake
		)
		let cancelledBeforeEntry = Task {
			try await beforeEntryPayload.exportedImageFileURLs()
		}
		cancelledBeforeEntry.cancel()
		await #expect(throws: CancellationError.self) {
			_ = try await cancelledBeforeEntry.value
		}
		#expect(beforeEntryFake.callCount == 0)

		let gated = GatedImageFileExporter()
		let gatedPayload = RegisterDragPayload(
			register: register,
			imageExporter: gated
		)
		let delayed = Task {
			try await gatedPayload.exportedImageFileURLs()
		}
		await gated.waitForRequest()
		delayed.cancel()
		gated.finish(with: [0: pngURL])
		await #expect(throws: CancellationError.self) {
			_ = try await delayed.value
		}
	}
}
