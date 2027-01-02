import CoreTransferable
import Foundation
import Testing
import UniformTypeIdentifiers

@testable import Put

extension RegisterDragPayloadTests {
	@Test
	func nonImageCardKeepsInternalPayloadAndDoesNotExposeOrInvokeFileExport()
		async throws
	{
		let fake = FakeImageFileExporter(
			result: .success([0: URL(fileURLWithPath: "/tmp/never-used.png")])
		)
		let register = try ImageExportFixtures.register(
			kind: .text,
			snapshot: .plainText("Hello"),
			text: "Hello"
		)
		let payload = RegisterDragPayload(
			register: register,
			imageExporter: fake
		)

		#expect(!payload.supportsExternalFile)

		let provider = NSItemProvider()
		provider.register(payload)
		#expect(
			provider.registeredTypeIdentifiers.contains(
				UTType.putDragPayload.identifier
			)
		)
		#expect(
			provider.registeredTypeIdentifiers.contains(
				UTType.utf8PlainText.identifier
			)
		)
		let textData: Data = try await withCheckedThrowingContinuation {
			continuation in
			provider.loadDataRepresentation(
				forTypeIdentifier: UTType.utf8PlainText.identifier
			) {
				data,
				error in
				if let data {
					continuation.resume(returning: data)
				} else {
					continuation.resume(throwing: error ?? LoadFailure())
				}
			}
		}
		#expect(textData == Data("Hello".utf8))

		let decoded = try await loadInternalPayload(from: provider)
		guard case .register(let registerID) = decoded.kind else {
			Issue.record("Expected internal Register drag payload")
			return
		}
		#expect(registerID == register.id)

		#expect(try await payload.exportedImageFileURLs().isEmpty)
		#expect(fake.callCount == 0)
	}

	@Test func multiItemAndMultiRegisterTextDragsDoNotExportPartialText() throws
	{
		let item = PasteboardSnapshot.plainText("First").items[0]
		let second = PasteboardSnapshot.plainText("Second").items[0]
		let multiItem = try ImageExportFixtures.register(
			kind: .text,
			snapshot: PasteboardSnapshot(items: [item, second]),
			text: "First"
		)
		let multiItemProvider = NSItemProvider()
		multiItemProvider.register(RegisterDragPayload(register: multiItem))
		#expect(
			!multiItemProvider.registeredTypeIdentifiers.contains(
				UTType.utf8PlainText.identifier
			)
		)

		let single = try ImageExportFixtures.register(
			kind: .text,
			snapshot: .plainText("First"),
			text: "First"
		)
		let selectionProvider = NSItemProvider()
		selectionProvider.register(
			RegisterDragPayload(
				register: single,
				internalPayload: .registers([single.id, UUID()])
			)
		)
		#expect(
			!selectionProvider.registeredTypeIdentifiers.contains(
				UTType.utf8PlainText.identifier
			)
		)
		#expect(
			selectionProvider.registeredTypeIdentifiers.contains(
				UTType.putDragPayload.identifier
			)
		)
	}

	@Test func richTextDragOffersOriginalFormattingAndPlainText() async throws {
		let rtf = Data("{\\\\rtf1 formatted}".utf8)
		let item = ImageExportFixtures.item([
			(PasteboardTypeName.rtf, rtf),
			(PasteboardTypeName.utf8PlainText, Data("formatted".utf8)),
		])
		let register = try ImageExportFixtures.register(
			kind: .richText,
			snapshot: PasteboardSnapshot(items: [item]),
			text: "formatted"
		)
		let provider = NSItemProvider()
		provider.register(RegisterDragPayload(register: register))
		#expect(
			provider.registeredTypeIdentifiers.contains(UTType.rtf.identifier)
		)
		#expect(
			provider.registeredTypeIdentifiers.contains(
				UTType.utf8PlainText.identifier
			)
		)
		let exported: Data = try await withCheckedThrowingContinuation {
			continuation in
			provider.loadDataRepresentation(
				forTypeIdentifier: UTType.rtf.identifier
			) { data, error in
				if let data {
					continuation.resume(returning: data)
				} else {
					continuation.resume(throwing: error ?? LoadFailure())
				}
			}
		}
		#expect(exported == rtf)
		#expect(
			try await loadInternalPayload(from: provider)
				== .register(register.id)
		)
	}

	@Test func singleFileDragExportsFileAndRejectsMissingFile() async throws {
		let url = FileManager.default.temporaryDirectory
			.appendingPathComponent(UUID().uuidString)
		let contents = Data("file contents".utf8)
		try contents.write(to: url)
		defer { try? FileManager.default.removeItem(at: url) }
		let item = ImageExportFixtures.item([
			(PasteboardTypeName.fileURL, Data(url.absoluteString.utf8))
		])
		let register = try ImageExportFixtures.register(
			kind: .files,
			snapshot: PasteboardSnapshot(items: [item])
		)
		let provider = NSItemProvider()
		provider.register(RegisterDragPayload(register: register))
		#expect(
			provider.registeredTypeIdentifiers.contains(
				UTType.fileURL.identifier
			)
		)
		#expect(try await loadFileURLFile(from: provider).data == contents)
		try FileManager.default.removeItem(at: url)
		await #expect(throws: (any Error).self) {
			_ = try await loadFileURLFile(from: provider)
		}
	}
}
