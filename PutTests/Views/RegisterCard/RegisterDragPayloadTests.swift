import CoreTransferable
import Foundation
import Testing
import UniformTypeIdentifiers

@testable import Put

struct RegisterDragPayloadTests {
    private struct LoadFailure: Error {}

    private func loadInternalPayload(
        from provider: NSItemProvider
    ) async throws -> PutDragPayload {
        try await withCheckedThrowingContinuation { continuation in
            provider.loadTransferable(type: PutDragPayload.self) { result in
                continuation.resume(with: result)
            }
        }
    }

    private func loadFileURLFile(
        from provider: NSItemProvider
    ) async throws -> (name: String, data: Data) {
        try await withCheckedThrowingContinuation { continuation in
            provider.loadFileRepresentation(
                forTypeIdentifier: UTType.fileURL.identifier
            ) { url, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                guard let url else {
                    continuation.resume(throwing: LoadFailure())
                    return
                }
                do {
                    let data = try Data(contentsOf: url)
                    continuation.resume(returning: (url.lastPathComponent, data))
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    @Test func imageCardExposesFileURLRepresentationThroughExporterAndRetainsInternalPayload()
        async throws
    {
        let (root, exporter) = try ImageExportFixtures.makeExporter()
        defer { try? FileManager.default.removeItem(at: root) }
        let snapshot = PasteboardSnapshot(items: [ImageExportFixtures.pngItem()])
        let register = try ImageExportFixtures.register(snapshot: snapshot)
        let payload = RegisterDragPayload(register: register, imageExporter: exporter)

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
        guard case .register(let internalID) = payload.internalPayload.kind else {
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
        #expect(try Data(contentsOf: deterministicURL) == ImageExportFixtures.pngBytes)

        let exported = try await loadFileURLFile(from: provider)
        #expect(exported.name == "0.png")
        #expect(exported.data == ImageExportFixtures.pngBytes)
    }

    @Test func multiImageCardExposesEveryDeterministicExportedFileInItemOrder() async throws {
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
        let payload = RegisterDragPayload(register: register, imageExporter: exporter)

        let urls = try await payload.exportedImageFileURLs()
        #expect(urls.count == 2)
        #expect(
            urls[0].path
                == exporter.fileURL(for: register.id, itemIndex: 0, fileExtension: "png").path
        )
        #expect(
            urls[1].path
                == exporter.fileURL(for: register.id, itemIndex: 2, fileExtension: "jpeg").path
        )
        #expect(try Data(contentsOf: urls[0]) == ImageExportFixtures.pngBytes)
        #expect(try Data(contentsOf: urls[1]) == ImageExportFixtures.jpegBytes)

        let provider = NSItemProvider()
        provider.register(payload)
        let exported = try await loadFileURLFile(from: provider)
        #expect(exported.name == "0.png")
        #expect(exported.data == ImageExportFixtures.pngBytes)
    }

    @Test func nonImageCardKeepsInternalPayloadAndDoesNotExposeOrInvokeFileExport()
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
        let payload = RegisterDragPayload(register: register, imageExporter: fake)

        #expect(!payload.supportsExternalFile)

        let provider = NSItemProvider()
        provider.register(payload)
        #expect(provider.registeredTypeIdentifiers.contains(UTType.putDragPayload.identifier))
        #expect(provider.registeredTypeIdentifiers.contains(UTType.utf8PlainText.identifier))
        let textData: Data = try await withCheckedThrowingContinuation { continuation in
            provider.loadDataRepresentation(forTypeIdentifier: UTType.utf8PlainText.identifier) {
                data, error in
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

    @Test func multiItemAndMultiRegisterTextDragsDoNotExportPartialText() throws {
        let item = PasteboardSnapshot.plainText("First").items[0]
        let second = PasteboardSnapshot.plainText("Second").items[0]
        let multiItem = try ImageExportFixtures.register(
            kind: .text,
            snapshot: PasteboardSnapshot(items: [item, second]),
            text: "First"
        )
        let multiItemProvider = NSItemProvider()
        multiItemProvider.register(RegisterDragPayload(register: multiItem))
        #expect(!multiItemProvider.registeredTypeIdentifiers.contains(UTType.utf8PlainText.identifier))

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
        #expect(!selectionProvider.registeredTypeIdentifiers.contains(UTType.utf8PlainText.identifier))
        #expect(selectionProvider.registeredTypeIdentifiers.contains(UTType.putDragPayload.identifier))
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
        #expect(provider.registeredTypeIdentifiers.contains(UTType.rtf.identifier))
        #expect(provider.registeredTypeIdentifiers.contains(UTType.utf8PlainText.identifier))
        let exported: Data = try await withCheckedThrowingContinuation { continuation in
            provider.loadDataRepresentation(forTypeIdentifier: UTType.rtf.identifier) { data, error in
                if let data {
                    continuation.resume(returning: data)
                } else {
                    continuation.resume(throwing: error ?? LoadFailure())
                }
            }
        }
        #expect(exported == rtf)
        #expect(try await loadInternalPayload(from: provider) == .register(register.id))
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
        #expect(provider.registeredTypeIdentifiers.contains(UTType.fileURL.identifier))
        #expect(try await loadFileURLFile(from: provider).data == contents)
        try FileManager.default.removeItem(at: url)
        await #expect(throws: (any Error).self) {
            _ = try await loadFileURLFile(from: provider)
        }
    }

    @Test func exportFailureDegradesWithoutCrashingAndKeepsInternalPayload() async throws {
        let snapshot = PasteboardSnapshot(items: [ImageExportFixtures.pngItem()])
        let register = try ImageExportFixtures.register(snapshot: snapshot)
        let throwing = FakeImageFileExporter(result: .failure(FakeImageExportError()))
        let failedPayload = RegisterDragPayload(register: register, imageExporter: throwing)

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
        let emptyPayload = RegisterDragPayload(register: register, imageExporter: empty)
        #expect(try await emptyPayload.exportedImageFileURLs().isEmpty)
        let emptyProvider = NSItemProvider()
        emptyProvider.register(emptyPayload)
        await #expect(throws: (any Error).self) {
            _ = try await loadFileURLFile(from: emptyProvider)
        }

        let missingFile = FakeImageFileExporter(
            result: .success([0: URL(fileURLWithPath: "/tmp/put-drag-missing.png")])
        )
        let missingPayload = RegisterDragPayload(register: register, imageExporter: missingFile)
        #expect(try await missingPayload.exportedImageFileURLs().count == 1)
        let missingProvider = NSItemProvider()
        missingProvider.register(missingPayload)
        await #expect(throws: (any Error).self) {
            _ = try await loadFileURLFile(from: missingProvider)
        }
    }

    @Test func repeatedDragExportReusesDeterministicFileWithoutCreatingDuplicates() async throws {
        let (root, exporter) = try ImageExportFixtures.makeExporter()
        defer { try? FileManager.default.removeItem(at: root) }
        let snapshot = PasteboardSnapshot(items: [ImageExportFixtures.pngItem()])
        let register = try ImageExportFixtures.register(snapshot: snapshot)

        let firstPayload = RegisterDragPayload(register: register, imageExporter: exporter)
        let secondPayload = RegisterDragPayload(register: register, imageExporter: exporter)

        let firstURL = try #require(try await firstPayload.exportedImageFileURLs().first)
        let secondURL = try #require(try await secondPayload.exportedImageFileURLs().first)
        #expect(firstURL.standardizedFileURL.path == secondURL.standardizedFileURL.path)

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
        #expect(repairedURL.standardizedFileURL.path == firstURL.standardizedFileURL.path)
        #expect(try Data(contentsOf: repairedURL) == ImageExportFixtures.pngBytes)
        let repairedEntries = try FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: nil
        )
        #expect(repairedEntries.map(\.lastPathComponent) == ["0.png"])
    }

    @Test func dragExportRunsOffMainActorAndCancellationDiscardsStaleWork() async throws {
        let pngURL = URL(fileURLWithPath: "/tmp/put-drag-test.png")
        let fake = FakeImageFileExporter(result: .success([0: pngURL]))
        let register = try ImageExportFixtures.register(
            snapshot: .init(items: [ImageExportFixtures.pngItem()])
        )
        let payload = RegisterDragPayload(register: register, imageExporter: fake)
        _ = try await payload.exportedImageFileURLs()
        #expect(fake.entryMainThreadFlags == [false])

        let beforeEntryFake = FakeImageFileExporter(result: .success([0: pngURL]))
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
        let gatedPayload = RegisterDragPayload(register: register, imageExporter: gated)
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

    @Test func overlayStoreSuppliesImageExporterToLoadedCardDragPayload() async throws {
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
            active: [RegisterSummary(id: image.id), RegisterSummary(id: text.id)],
            loaded: loaded
        )
        let overlay = OverlayStore(loader: loader, imageExporter: exporter)
        overlay.markPresented()
        await overlay.waitForPendingSummaryLoad()
        await overlay.setVisibleRange(0..<2)

        let imageRegister = try #require(overlay.loadedRegister(for: image.id)?.snapshot)
        let imagePayload = overlay.dragPayload(for: imageRegister)
        let urls = try await imagePayload.exportedImageFileURLs()
        #expect(urls.count == 1)
        #expect(
            urls[0].path
                == exporter.fileURL(for: image.id, itemIndex: 0, fileExtension: "png").path
        )
        #expect(FileManager.default.fileExists(atPath: urls[0].path))

        let textRegister = try #require(overlay.loadedRegister(for: text.id)?.snapshot)
        let textPayload = overlay.dragPayload(for: textRegister)
        #expect(try await textPayload.exportedImageFileURLs().isEmpty)
    }
}
