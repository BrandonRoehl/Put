import Foundation
import Testing

@testable import Put

struct ImageExportCommitTests {
    @Test func settingOffProducesByteForByteUnchangedSnapshotAndSkipsExporter() async throws {
        let snapshot = PasteboardSnapshot(items: [
            ImageExportFixtures.pngItem(),
            ImageExportFixtures.item([(PasteboardTypeName.jpeg, ImageExportFixtures.jpegBytes)]),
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
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        #expect(
            try encoder.encode(plan.pasteboardSnapshot)
                == encoder.encode(snapshot)
        )
        #expect(fake.callCount == 0)

        let defaultPlan = try #require(await CommitPlanner.plan(for: register))
        #expect(defaultPlan.pasteboardSnapshot == snapshot)
    }

    @Test func settingOnAppendsOneFileURLPerImageItemPreservingOrderAndMixedItems()
        async throws
    {
        let (root, exporter) = try ImageExportFixtures.makeExporter()
        defer { try? FileManager.default.removeItem(at: root) }

        let firstItem = ImageExportFixtures.item([
            (PasteboardTypeName.tiff, ImageExportFixtures.tiffBytes),
            (PasteboardTypeName.png, ImageExportFixtures.pngBytes),
        ])
        let textItem = ImageExportFixtures.item([
            (PasteboardTypeName.utf8PlainText, Data("caption".utf8))
        ])
        let secondImageItem = ImageExportFixtures.item([
            (PasteboardTypeName.jpeg, ImageExportFixtures.jpegBytes),
            ("public.heic", ImageExportFixtures.heicBytes),
        ])
        let fileItem = ImageExportFixtures.item([
            (PasteboardTypeName.fileURL, Data("file:///tmp/other.pdf".utf8))
        ])
        let snapshot = PasteboardSnapshot(items: [
            firstItem, textItem, secondImageItem, fileItem,
        ])
        let register = try ImageExportFixtures.register(snapshot: snapshot)

        let plan = try #require(
            await CommitPlanner.plan(
                for: register,
                pasteImagesAsFiles: true,
                imageExporter: exporter
            )
        )
        let items = plan.pasteboardSnapshot.items
        #expect(items.count == 4)

        let firstURL = exporter.fileURL(
            for: register.id,
            itemIndex: 0,
            fileExtension: "png"
        )
        let secondURL = exporter.fileURL(
            for: register.id,
            itemIndex: 2,
            fileExtension: "jpeg"
        )
        #expect(
            items[0].representations
                == firstItem.representations + [
                    PasteboardRepresentationSnapshot(
                        type: PasteboardTypeName.fileURL,
                        data: Data(firstURL.absoluteString.utf8)
                    )
                ])
        #expect(items[1] == textItem)
        #expect(
            items[2].representations
                == secondImageItem.representations + [
                    PasteboardRepresentationSnapshot(
                        type: PasteboardTypeName.fileURL,
                        data: Data(secondURL.absoluteString.utf8)
                    )
                ])
        #expect(items[3] == fileItem)
        #expect(items[0].fileURLs == [firstURL])
        #expect(items[2].fileURLs == [secondURL])
        #expect(items[1].fileURLs.isEmpty)
        #expect(items[3].fileURLs == [URL(fileURLWithPath: "/tmp/other.pdf")])
        #expect(try Data(contentsOf: firstURL) == ImageExportFixtures.pngBytes)
        #expect(try Data(contentsOf: secondURL) == ImageExportFixtures.jpegBytes)
        #expect(
            items[0].representations.dropLast().map(\.type)
                == firstItem.representations.map(\.type)
        )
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
            snapshot: FileTestFixtures.snapshot(files: [URL(fileURLWithPath: "/tmp/a.pdf")])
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

    @Test func exportFailureAndNoUsableImageFallBackToOriginalSnapshot() async throws {
        let snapshot = PasteboardSnapshot(items: [ImageExportFixtures.pngItem()])
        let register = try ImageExportFixtures.register(snapshot: snapshot)

        let throwing = FakeImageFileExporter(result: .failure(FakeImageExportError()))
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
                PasteboardRepresentationSnapshot(type: PasteboardTypeName.png, data: Data())
            ])
        ])
        let unusableRegister = try ImageExportFixtures.register(snapshot: unusableSnapshot)
        let fallbackPlan = try #require(
            await CommitPlanner.plan(
                for: unusableRegister,
                pasteImagesAsFiles: true,
                imageExporter: exporter
            )
        )
        #expect(fallbackPlan.pasteboardSnapshot == unusableSnapshot)
    }

    @Test func plainTextModeFallbackKeepsFileURLForImageOnlyButNotMixedProjection()
        async throws
    {
        let (root, exporter) = try ImageExportFixtures.makeExporter()
        defer { try? FileManager.default.removeItem(at: root) }

        let imageOnly = PasteboardSnapshot(items: [ImageExportFixtures.pngItem()])
        let imageRegister = try ImageExportFixtures.register(snapshot: imageOnly)
        let fallback = try #require(
            await CommitPlanner.plan(
                for: imageRegister,
                plainTextOnly: true,
                pasteImagesAsFiles: true,
                imageExporter: exporter
            )
        )
        #expect(!fallback.isPlainTextOnly)
        #expect(fallback.pasteboardSnapshot.items.count == 1)
        #expect(
            fallback.pasteboardSnapshot.items[0].representations.map(\.type)
                == [PasteboardTypeName.png, PasteboardTypeName.fileURL]
        )
        let fileURL = try #require(fallback.pasteboardSnapshot.items[0].firstFileURL)
        #expect(try Data(contentsOf: fileURL) == ImageExportFixtures.pngBytes)

        let mixed = PasteboardSnapshot(items: [
            ImageExportFixtures.pngItem(),
            ImageExportFixtures.item([
                (PasteboardTypeName.utf8PlainText, Data("caption".utf8))
            ]),
        ])
        let mixedRegister = try ImageExportFixtures.register(snapshot: mixed)
        let fake = FakeImageFileExporter(
            result: .success([0: URL(fileURLWithPath: "/tmp/never-used.png")])
        )
        let projected = try #require(
            await CommitPlanner.plan(
                for: mixedRegister,
                plainTextOnly: true,
                pasteImagesAsFiles: true,
                imageExporter: fake
            )
        )
        #expect(projected.isPlainTextOnly)
        #expect(projected.pasteboardSnapshot == .plainText("caption"))
        #expect(fake.callCount == 0)
    }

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

        let snapshot = PasteboardSnapshot(items: [ImageExportFixtures.pngItem()])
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
        let exportedSnapshot = try #require(harness.pasteboard.writtenSnapshots.last)
        let exportedURL = try #require(exportedSnapshot.items.first?.firstFileURL)
        #expect(
            exportedSnapshot.items.first?.representations.map(\.type) == [
                PasteboardTypeName.png, PasteboardTypeName.fileURL,
            ])
        #expect(try Data(contentsOf: exportedURL) == ImageExportFixtures.pngBytes)

        model.setPasteImagesAsFiles(false)
        await harness.commit(register).value
        #expect(harness.pasteboard.writtenSnapshots.last == snapshot)
    }

    @Test func exporterRunsOffMainActorAndCancellationStopsPlanWithoutFallback()
        async throws
    {
        let snapshot = PasteboardSnapshot(items: [ImageExportFixtures.pngItem()])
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

    @Test func exportsAreDerivedCacheNotPersistedProjectedOrCounted() async throws {
        let (root, exporter) = try ImageExportFixtures.makeExporter()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try StorageFixtures.makeStore(imageExportMaintenance: exporter)
        try store.saveRegisterBin(.clipboardHistory(updatedAt: ImageExportFixtures.base))
        let snapshot = PasteboardSnapshot(items: [ImageExportFixtures.pngItem()])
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
        let exportedURL = try #require(plan.pasteboardSnapshot.items.first?.firstFileURL)
        #expect(exportedURL.path.hasPrefix(root.path))
        #expect(try Data(contentsOf: exportedURL) == ImageExportFixtures.pngBytes)

        let reloaded = try #require(try store.register(id: register.id))
        #expect(reloaded == saved)
        #expect(reloaded.persistedByteCount == persistedBytes)
        #expect(reloaded.capturedSnapshot?.containsFileReferences == false)
        #expect(try store.projectionSnapshot().registers.isEmpty)
    }
}

struct ImageExportCleanupTests {
    @Test func deleteAndClearRemoveExportFiles() async throws {
        let (root, exporter) = try ImageExportFixtures.makeExporter()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try StorageFixtures.makeStore(imageExportMaintenance: exporter)
        try store.saveRegisterBin(.clipboardHistory(updatedAt: ImageExportFixtures.base))

        let first = try ImageExportFixtures.register(
            snapshot: .init(items: [ImageExportFixtures.pngItem()]))
        let second = try ImageExportFixtures.register(
            snapshot: .init(items: [ImageExportFixtures.pngItem(ImageExportFixtures.tiffBytes)])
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
        let firstURL = try #require(firstPlan.pasteboardSnapshot.items.first?.firstFileURL)
        let secondURL = try #require(secondPlan.pasteboardSnapshot.items.first?.firstFileURL)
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
        let store = try StorageFixtures.makeStore(imageExportMaintenance: exporter)
        try store.saveRegisterBin(.clipboardHistory(updatedAt: ImageExportFixtures.base))
        try store.setSetting("1", forKey: HistoryCapacity.settingKey)

        let first = try ImageExportFixtures.register(
            snapshot: .init(items: [ImageExportFixtures.pngItem()]))
        try store.saveRegister(first)
        let firstPlan = try #require(
            await CommitPlanner.plan(
                for: first,
                pasteImagesAsFiles: true,
                imageExporter: exporter
            )
        )
        let firstURL = try #require(firstPlan.pasteboardSnapshot.items.first?.firstFileURL)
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

    @Test func inUsePasteboardFileIsNotRemovedUntilPasteboardReplaced() async throws {
        let (root, exporter) = try ImageExportFixtures.makeExporter()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try StorageFixtures.makeStore(imageExportMaintenance: exporter)
        try store.saveRegisterBin(.clipboardHistory(updatedAt: ImageExportFixtures.base))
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

    @Test func launchSweepRemovesOrphanExportsAndKeepsExistingRegisters() async throws {
        let (root, exporter) = try ImageExportFixtures.makeExporter()
        defer { try? FileManager.default.removeItem(at: root) }
        let kept = try ImageExportFixtures.register(
            snapshot: .init(items: [ImageExportFixtures.pngItem()]))
        let orphan = try ImageExportFixtures.register(
            snapshot: .init(items: [ImageExportFixtures.pngItem()]))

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
