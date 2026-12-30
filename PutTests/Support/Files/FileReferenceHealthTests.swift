import Foundation
import Testing

@testable import Put

struct FileReferenceHealthTests {
    @Test func missingReferencesRelinkOneAtATimeBlockCommitAndPersist() async throws {
        let root = try FileTestFixtures.makeTempDirectory()
        let fileA = try FileTestFixtures.writeFile("a.txt", in: root)
        let fileB = try FileTestFixtures.writeFile("b.txt", in: root)
        let harness = try FileCaptureHarness(storageMode: .reference)
        let registerID = try #require(
            (await harness.copySnapshot(
                FileTestFixtures.snapshot(files: [fileA, fileB])
            ))?.registerID
        )
        let captured = try #require(try harness.store.register(id: registerID))
        try FileManager.default.removeItem(at: fileA)
        try FileManager.default.removeItem(at: fileB)

        let service = harness.fileReferences
        #expect(
            service.missingReferences(for: captured).map(\.index) == [0, 1]
        )
        #expect(
            service.missingReferences(for: captured).map(\.displayName)
                == ["a.txt", "b.txt"]
        )
        #expect(await CommitPlanner.plan(for: captured, fileReferences: service) == nil)
        #expect(
            await CommitPlanner.plan(
                for: captured,
                plainTextOnly: true,
                fileReferences: service
            ) == nil
        )
        #expect(await CommitPlanner.plan(for: captured, fileReferences: nil) == nil)

        let pasteboard = FakePasteboard()
        let presenter = FakeToastPresenter()
        let executor = CommitExecutor(
            pasteboard: pasteboard,
            toastPresenter: presenter,
            recordOwnWrite: { _ in }
        )
        let overlayStore = OverlayStore(
            store: harness.store,
            fileReferences: service,
            loader: SwiftDataRegisterLoader(
                container: (harness.store as! SwiftDataPutStore).container,
                fileReferences: service
            )
        )
        let controller = OverlayController(
            store: overlayStore,
            menuController: AppMenuController(),
            commitExecutor: executor,
            modifierFlagsProvider: { [] }
        )
        await overlayStore.presentForTesting()
        #expect(overlayStore.missingReferences(for: registerID).count == 2)
        var committed: [UUID] = []
        overlayStore.onCommit = { committed.append($0.id) }
        overlayStore.commitSelected()
        await overlayStore.waitForPendingRegisterAction()
        overlayStore.commit(registerID: registerID)
        await overlayStore.waitForPendingRegisterAction()
        #expect(committed.isEmpty)
        await controller.commit(captured)?.value
        #expect(pasteboard.writtenSnapshots.isEmpty)

        let replacementA = try FileTestFixtures.writeFile("new-a.txt", in: root)
        let firstRelinked = try await service.relink(
            registerID: registerID,
            referenceIndex: 0,
            to: replacementA,
            in: harness.store
        )
        #expect(firstRelinked.localMetadata?.files[0].displayName == "new-a.txt")
        #expect(firstRelinked.localMetadata?.files[1].displayName == "b.txt")
        let persisted = try #require(try harness.store.register(id: registerID))
        #expect(persisted.localMetadata?.files[0].displayName == "new-a.txt")
        #expect(service.missingReferences(for: persisted).map(\.index) == [1])
        #expect(await CommitPlanner.plan(for: persisted, fileReferences: service) == nil)
        await overlayStore.reloadRegistersForTesting()
        #expect(overlayStore.missingReferences(for: registerID).map(\.index) == [1])

        let replacementB = try FileTestFixtures.writeFile("new-b.txt", in: root)
        _ = try await service.relink(
            registerID: registerID,
            referenceIndex: 1,
            to: replacementB,
            in: harness.store
        )
        let healthy = try #require(try harness.store.register(id: registerID))
        #expect(service.missingReferences(for: healthy).isEmpty)
        await overlayStore.reloadRegistersForTesting()
        #expect(overlayStore.missingReferences(for: registerID).isEmpty)
        #expect(healthy.searchableText.contains("new-a.txt"))
        #expect(healthy.searchableText.contains("new-b.txt"))

        let plan = try #require(
            await CommitPlanner.plan(for: healthy, fileReferences: service)
        )
        #expect(
            plan.pasteboardSnapshot.items.compactMap(\.firstFileURL)
                == [replacementA, replacementB]
        )
        await controller.commit(healthy)?.value
        #expect(pasteboard.writtenSnapshots.last == plan.pasteboardSnapshot)
        await overlayStore.presentForTesting()
        overlayStore.commit(registerID: registerID)
        await overlayStore.waitForPendingRegisterAction()
        #expect(committed == [registerID])
    }

    @Test func lazyCachedActionRechecksReferencedFileHealthBeforeCommit() async throws {
        let store = try StorageFixtures.makeStore()
        try store.saveRegisterBin(.clipboardHistory(updatedAt: CaptureTestSupport.baseTime))
        let harness = try FileCaptureHarness(store: store)
        let root = try FileTestFixtures.makeTempDirectory()
        let fileA = try FileTestFixtures.writeFile("a.txt", in: root)
        let fileB = try FileTestFixtures.writeFile("b.txt", in: root)
        let outcome = try #require(
            await harness.copySnapshot(FileTestFixtures.snapshot(files: [fileA, fileB]))
        )
        let registerID = try #require(outcome.registerID)
        let loader = SwiftDataRegisterLoader(
            container: store.container,
            fileReferences: harness.fileReferences
        )
        var committed: [RegisterSnapshot] = []
        let overlay = OverlayStore(
            store: store,
            fileReferences: harness.fileReferences,
            loader: loader
        )
        overlay.onCommit = { committed.append($0) }
        overlay.markPresented()
        await overlay.waitForPendingSummaryLoad()
        await overlay.setVisibleRange(0..<1)
        #expect(overlay.loadedRegister(for: registerID) != nil)
        #expect(overlay.missingReferences(for: registerID).isEmpty)

        try FileManager.default.removeItem(at: fileA)
        let blocked = await overlay.commitSelectedLazily()
        #expect(blocked == nil)
        #expect(committed.isEmpty)

        _ = try FileTestFixtures.writeFile("a.txt", in: root)
        let submitted = await overlay.commitSelectedLazily()
        #expect(submitted?.id == registerID)
        #expect(committed.count == 1)
        let register = try #require(committed.first)
        let plan = try #require(
            await CommitPlanner.plan(for: register, fileReferences: harness.fileReferences)
        )
        #expect(
            plan.pasteboardSnapshot.items.compactMap(\.firstFileURL)
                == [fileA, fileB]
        )
    }

    @Test func bookmarkResolutionFailureIsReportedAsMissing() async throws {
        let root = try FileTestFixtures.makeTempDirectory()
        let file = try FileTestFixtures.writeFile("doc.txt", in: root)
        let harness = try FileCaptureHarness(storageMode: .reference)
        let registerID = try #require(
            (await harness.copySnapshot(
                FileTestFixtures.snapshot(files: [file])
            ))?.registerID
        )
        let register = try #require(try harness.store.register(id: registerID))
        let bookmark = try #require(firstBookmark(in: register))
        harness.bookmarks.failResolutionTokens.insert(bookmark)
        #expect(harness.fileReferences.missingReferences(for: register).count == 1)
        #expect(
            await CommitPlanner.plan(for: register, fileReferences: harness.fileReferences) == nil
        )
    }

    private func firstBookmark(in register: RegisterSnapshot) -> Data? {
        guard case .securityScopedBookmark(let data)? = register.localMetadata?.files.first?.kind
        else {
            return nil
        }
        return data
    }
}
