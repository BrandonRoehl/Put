import Foundation
import Testing

@testable import Put

struct OverlaySearchTests {
    private let base = CaptureTestSupport.baseTime
    private let historyID = RegisterBinIdentifiers.clipboardHistory

    private func rep(_ type: String, _ data: Data) -> PasteboardRepresentationSnapshot {
        PasteboardRepresentationSnapshot(type: type, data: data)
    }

    private func rep(_ type: String, _ string: String) -> PasteboardRepresentationSnapshot {
        rep(type, Data(string.utf8))
    }

    private func save(
        _ register: RegisterSnapshot,
        in store: SwiftDataPutStore
    ) throws -> RegisterSnapshot {
        try store.saveRegister(register)
        return register
    }

    private func textRegister(
        _ text: String,
        time: TimeInterval,
        sourceApp: String? = nil,
        boardID: UUID? = nil
    ) -> RegisterSnapshot {
        let date = base.addingTimeInterval(time)
        return RegisterSnapshot(
            id: UUID(),
            registerBinID: boardID ?? historyID,
            kind: .text,
            text: text,
            sourceAppName: sourceApp,
            isSyncEligible: true,
            captureTime: date,
            entryTime: date,
            updatedAt: date
        )
    }

    private func makeStore() throws -> SwiftDataPutStore {
        let store = try StorageFixtures.makeStore()
        try store.saveRegisterBin(.clipboardHistory(updatedAt: base))
        return store
    }

    private func makeOverlay(store: SwiftDataPutStore) -> OverlayStore {
        OverlayStore(
            store: store,
            loader: SwiftDataRegisterLoader(container: store.container)
        )
    }

    private func makeController(store: OverlayStore) -> OverlayController {
        let executor = CommitExecutor(
            pasteboard: FakePasteboard(),
            toastPresenter: FakeToastPresenter(),
            recordOwnWrite: { _ in }
        )
        return OverlayController(
            store: store,
            menuController: AppMenuController(),
            commitExecutor: executor
        )
    }

    @Test func searchMatchesTextRichLinkFilesSourceAppAndIgnoresImageBytes() async throws {
        let store = try makeStore()

        let text = try save(
            textRegister("Café Notes", time: 7, sourceApp: "Notes"),
            in: store
        )
        let richData = try #require(
            RichTextCodec.encode(
                NSAttributedString(string: "Résumé rich"),
                type: .rtf
            )
        )
        let richSnapshot = PasteboardSnapshot(items: [
            PasteboardItemSnapshot(representations: [
                rep(PasteboardTypeName.rtf, richData)
            ])
        ])
        let rich = try save(
            RegisterSnapshot(
                id: UUID(),
                registerBinID: historyID,
                kind: .richText,
                snapshotPayload: try JSONEncoder().encode(richSnapshot),
                isSyncEligible: true,
                captureTime: base.addingTimeInterval(6),
                entryTime: base.addingTimeInterval(6),
                updatedAt: base.addingTimeInterval(6)
            ),
            in: store
        )
        let linkSnapshot = PasteboardSnapshot(items: [
            PasteboardItemSnapshot(representations: [
                rep(PasteboardTypeName.url, "https://example.com/Unique-Path?x=1")
            ])
        ])
        let link = try save(
            RegisterSnapshot(
                id: UUID(),
                registerBinID: historyID,
                kind: .link,
                snapshotPayload: try JSONEncoder().encode(linkSnapshot),
                isSyncEligible: true,
                captureTime: base.addingTimeInterval(5),
                entryTime: base.addingTimeInterval(5),
                updatedAt: base.addingTimeInterval(5)
            ),
            in: store
        )

        let referencedMetadata = LocalRegisterMetadata(
            storageMode: .reference,
            files: [
                FileReferenceMetadata(
                    itemIndex: 0,
                    representationIndex: 0,
                    elementIndex: 0,
                    displayName: "Référencé Doc.pdf",
                    originalPath: "/tmp/Referenced Doc.pdf",
                    kind: .securityScopedBookmark(Data())
                )
            ]
        )
        let referenced = try save(
            RegisterSnapshot(
                id: UUID(),
                registerBinID: historyID,
                kind: .files,
                localMetadataPayload: try JSONEncoder().encode(referencedMetadata),
                isSyncEligible: false,
                captureTime: base.addingTimeInterval(4),
                entryTime: base.addingTimeInterval(4),
                updatedAt: base.addingTimeInterval(4)
            ),
            in: store
        )
        let copiedMetadata = LocalRegisterMetadata(
            storageMode: .storeCopies,
            files: [
                FileReferenceMetadata(
                    itemIndex: 0,
                    representationIndex: 0,
                    elementIndex: 0,
                    displayName: "Copied Réport.txt",
                    originalPath: "/original/Copied Report.txt",
                    kind: .managedCopy(relativePath: "copied.txt"),
                    managedByteCount: 10
                )
            ]
        )
        let copied = try save(
            RegisterSnapshot(
                id: UUID(),
                registerBinID: historyID,
                kind: .files,
                localMetadataPayload: try JSONEncoder().encode(copiedMetadata),
                isSyncEligible: false,
                captureTime: base.addingTimeInterval(3),
                entryTime: base.addingTimeInterval(3),
                updatedAt: base.addingTimeInterval(3)
            ),
            in: store
        )
        let snapshotNamedFile = try save(
            RegisterSnapshot(
                id: UUID(),
                registerBinID: historyID,
                kind: .files,
                snapshotPayload: try JSONEncoder().encode(
                    PasteboardSnapshot(items: [
                        PasteboardItemSnapshot(representations: [
                            rep(PasteboardTypeName.fileURL, "file:///tmp/Snapshot%20Fallback.txt")
                        ])
                    ])
                ),
                isSyncEligible: false,
                captureTime: base.addingTimeInterval(2),
                entryTime: base.addingTimeInterval(2),
                updatedAt: base.addingTimeInterval(2)
            ),
            in: store
        )
        let sourceApp = try save(
            textRegister("Unrelated body", time: 1, sourceApp: "Safari"),
            in: store
        )
        let image = try save(
            RegisterSnapshot(
                id: UUID(),
                registerBinID: historyID,
                kind: .image,
                snapshotPayload: try JSONEncoder().encode(
                    PasteboardSnapshot(items: [
                        PasteboardItemSnapshot(representations: [
                            rep(PasteboardTypeName.png, "HiddenOcrText")
                        ])
                    ])
                ),
                isSyncEligible: false,
                captureTime: base,
                entryTime: base,
                updatedAt: base
            ),
            in: store
        )

        let overlay = makeOverlay(store: store)
        await overlay.presentForTesting()

        func visibleIDs(for query: String) async -> [UUID] {
            await overlay.updateSearchForTesting(query)
            return overlay.visibleRegisters.map(\.id)
        }

        #expect(await visibleIDs(for: "CAFE") == [text.id])
        #expect(await visibleIDs(for: "resume") == [rich.id])
        #expect(await visibleIDs(for: "unique-path") == [link.id])
        #expect(await visibleIDs(for: "reference doc") == [referenced.id])
        #expect(await visibleIDs(for: "copied report") == [copied.id])
        #expect(await visibleIDs(for: "snapshot fallback") == [snapshotNamedFile.id])
        #expect(await visibleIDs(for: "safari") == [sourceApp.id])
        #expect(await visibleIDs(for: "hiddenocrtext").isEmpty)
        #expect(!image.matchesSearch("hidden"))
        #expect(overlay.emptyState == .noSearchResults)
    }

    @Test func searchIsScopedToActiveRegisterBinOrdersAndSelectsFirstVisible() async throws {
        let store = try makeStore()
        let board = try store.createRegisterBin(name: "Other", color: .blue, at: base)
        let newest = try save(
            textRegister("Alpha One", time: 10),
            in: store
        )
        let beta = try save(textRegister("Beta", time: 9), in: store)
        let oldest = try save(textRegister("Alphabet", time: 8), in: store)
        _ = try save(
            textRegister("Alpha Hidden", time: 7, boardID: board.id),
            in: store
        )

        let overlay = makeOverlay(store: store)
        await overlay.presentForTesting()
        #expect(overlay.visibleRegisters.map(\.text) == ["Alpha One", "Beta", "Alphabet"])
        overlay.selectNext()
        #expect(overlay.selectedRegisterID == beta.id)

        let initialScrollToken = overlay.scrollToStartToken
        await overlay.updateSearchForTesting("ALPHA")
        #expect(overlay.visibleRegisters.map(\.id) == [newest.id, oldest.id])
        #expect(overlay.selectedRegisterID == newest.id)
        #expect(overlay.selectedRegister?.text == "Alpha One")
        #expect(overlay.scrollToStartToken > initialScrollToken)

        let alphaScrollToken = overlay.scrollToStartToken
        await overlay.updateSearchForTesting("beta")
        #expect(overlay.visibleRegisters.map(\.text) == ["Beta"])
        #expect(overlay.selectedRegister?.text == "Beta")
        #expect(overlay.scrollToStartToken > alphaScrollToken)

        let betaScrollToken = overlay.scrollToStartToken
        await overlay.updateSearchForTesting("missing")
        #expect(overlay.visibleRegisters.isEmpty)
        #expect(overlay.selectedRegisterID == nil)
        #expect(overlay.emptyState == .noSearchResults)
        #expect(overlay.emptyState?.symbolName == "magnifyingglass")
        #expect(overlay.emptyState?.message == "No matching Registers.")
        #expect(overlay.scrollToStartToken > betaScrollToken)

        let missingScrollToken = overlay.scrollToStartToken
        await overlay.updateSearchForTesting("")
        #expect(overlay.visibleRegisters.map(\.text) == ["Alpha One", "Beta", "Alphabet"])
        #expect(overlay.selectedRegister?.text == "Alpha One")
        #expect(overlay.scrollToStartToken > missingScrollToken)
        #expect(
            try store.registers(onRegisterBin: historyID).map(\.id)
                == [newest.id, beta.id, oldest.id]
        )
        overlay.selectNext()
        #expect(overlay.selectedRegister?.text == "Beta")
        overlay.selectNext()
        #expect(overlay.selectedRegister?.text == "Alphabet")
        overlay.selectPrevious()
        #expect(overlay.selectedRegister?.text == "Beta")

        await overlay.updateSearchForTesting("alpha")
        #expect(overlay.visibleRegisters.map(\.id) == [newest.id, oldest.id])
        #expect(overlay.selectedRegisterID == newest.id)
        let resetSearchToken = overlay.searchResetToken
        let resetScrollToken = overlay.scrollToStartToken
        await overlay.selectRegisterBinForTesting(id: board.id)
        #expect(overlay.searchQuery.isEmpty)
        #expect(overlay.visibleRegisters.map(\.text) == ["Alpha Hidden"])
        #expect(overlay.selectedRegister?.text == "Alpha Hidden")
        #expect(overlay.searchResetToken > resetSearchToken)
        #expect(overlay.scrollToStartToken > resetScrollToken)
    }

    @Test func searchToggleClearEscapeAndDismissResetState() async throws {
        let store = try makeStore()
        _ = try save(textRegister("Alpha Two", time: 2), in: store)
        let beta = try save(textRegister("Beta", time: 1), in: store)
        let emptyBoard = try store.createRegisterBin(name: "Empty", color: .gray, at: base)

        let overlay = makeOverlay(store: store)
        await overlay.presentForTesting()
        #expect(overlay.emptyState == nil)
        overlay.selectNext()
        #expect(overlay.selectedRegisterID == beta.id)
        let unsearchedScrollToken = overlay.scrollToStartToken

        overlay.toggleSearch()
        #expect(overlay.isSearchExpanded)
        await overlay.updateSearchForTesting("beta")
        #expect(overlay.visibleRegisters.map(\.text) == ["Beta"])
        #expect(overlay.selectedRegisterID == beta.id)
        overlay.toggleSearch()
        await overlay.collapseSearchForTesting()
        #expect(!overlay.isSearchExpanded)
        #expect(overlay.searchQuery.isEmpty)
        #expect(overlay.visibleRegisters.count == 2)
        #expect(overlay.selectedRegister?.text == "Beta")
        #expect(overlay.scrollToStartToken > unsearchedScrollToken)

        overlay.toggleSearch()
        await overlay.updateSearchForTesting("alpha")
        overlay.markDismissed()
        #expect(!overlay.isSearchExpanded)
        #expect(overlay.searchQuery.isEmpty)
        #expect(overlay.selectedRegisterID == nil)
        #expect(overlay.emptyState == nil)

        await overlay.presentForTesting()
        await overlay.selectRegisterBinForTesting(id: emptyBoard.id)
        #expect(overlay.emptyState == .customRegisterBin)
        overlay.toggleSearch()
        await overlay.updateSearchForTesting("nothing")
        #expect(overlay.emptyState == .noSearchResults)
        await overlay.updateSearchForTesting("")
        #expect(overlay.emptyState == .customRegisterBin)

        let controller = makeController(store: overlay)
        await overlay.selectRegisterBinForTesting(id: historyID)
        overlay.selectNext()
        #expect(overlay.selectedRegister?.text == "Beta")
        overlay.toggleSearch()
        await overlay.updateSearchForTesting("alpha")
        controller.handleEscape()
        await overlay.waitForPendingSummaryLoad()
        await overlay.setVisibleRange(0..<overlay.visibleRegisterSummaries.count)
        #expect(overlay.searchQuery.isEmpty)
        #expect(!overlay.isSearchExpanded)
        #expect(overlay.isPresented)
        #expect(overlay.selectedRegister?.text == "Beta")
        controller.handleEscape()
        #expect(!overlay.isPresented)
        #expect(!overlay.isSearchExpanded)
        #expect(overlay.selectedRegisterID == nil)
    }

    @Test func deletingOrMovingWhileFilteredKeepsSelectionAndFallsBackToNeighbor() async throws {
        let store = try makeStore()
        let custom = try store.createRegisterBin(name: "Custom", color: .purple, at: base)
        let newest = try save(textRegister("Newest", time: 3), in: store)
        let middle = try save(textRegister("Middle", time: 2), in: store)
        let oldest = try save(textRegister("Oldest", time: 1), in: store)

        let overlay = makeOverlay(store: store)
        await overlay.presentForTesting()
        overlay.selectNext()
        #expect(overlay.selectedRegisterID == middle.id)

        await overlay.updateSearchForTesting("newest")
        #expect(overlay.visibleRegisters.map(\.id) == [newest.id])
        #expect(overlay.selectedRegisterID == newest.id)
        try overlay.moveRegister(id: middle.id, to: custom.id)
        await overlay.loadVisibleRegistersForTesting()

        #expect(overlay.activeRegisterSummaries.map(\.id) == [newest.id, oldest.id])
        #expect(overlay.selectedRegisterID == newest.id)
        #expect(overlay.visibleRegisters.map(\.text) == ["Newest"])

        await overlay.updateSearchForTesting("newest")
        try overlay.deleteRegister(id: newest.id)
        await overlay.loadVisibleRegistersForTesting()
        #expect(overlay.activeRegisterSummaries.map(\.id) == [oldest.id])
        #expect(overlay.selectedRegisterID == oldest.id)
        #expect(overlay.visibleRegisters.isEmpty)

        await overlay.updateSearchForTesting("")
        #expect(overlay.selectedRegister?.text == "Oldest")

        let secondStore = try makeStore()
        let alpha = try save(textRegister("Alpha", time: 3), in: secondStore)
        let beta = try save(textRegister("Beta", time: 2), in: secondStore)
        let gamma = try save(textRegister("Gamma", time: 1), in: secondStore)
        let secondOverlay = makeOverlay(store: secondStore)
        await secondOverlay.presentForTesting()
        secondOverlay.selectNext()
        secondOverlay.selectNext()
        #expect(secondOverlay.selectedRegister?.text == "Gamma")

        await secondOverlay.updateSearchForTesting("alpha")
        #expect(secondOverlay.visibleRegisters.map(\.id) == [alpha.id])
        #expect(secondOverlay.selectedRegisterID == alpha.id)
        try secondOverlay.deleteRegister(id: alpha.id)
        await secondOverlay.loadVisibleRegistersForTesting()
        #expect(secondOverlay.activeRegisterSummaries.map(\.id) == [beta.id, gamma.id])
        #expect(secondOverlay.selectedRegisterID == beta.id)

        await secondOverlay.updateSearchForTesting("")
        #expect(secondOverlay.selectedRegister?.text == "Beta")
    }

    @Test func reloadWhileFilteredFallsBackToFullListNeighbor() async throws {
        let store = try makeStore()
        let newest = try save(textRegister("Newest", time: 3), in: store)
        let middle = try save(textRegister("Middle", time: 2), in: store)
        let oldest = try save(textRegister("Oldest", time: 1), in: store)

        let overlay = makeOverlay(store: store)
        await overlay.presentForTesting()
        overlay.selectNext()
        #expect(overlay.selectedRegisterID == middle.id)
        await overlay.updateSearchForTesting("newest")
        #expect(overlay.visibleRegisters.map(\.text) == ["Newest"])
        #expect(overlay.selectedRegisterID == newest.id)

        try store.deleteRegister(id: middle.id)
        await overlay.reloadRegistersForTesting()

        #expect(overlay.activeRegisterSummaries.map(\.id) == [newest.id, oldest.id])
        #expect(overlay.selectedRegisterID == newest.id)
        #expect(overlay.visibleRegisters.map(\.text) == ["Newest"])

        try store.deleteRegister(id: newest.id)
        await overlay.reloadRegistersForTesting()
        #expect(overlay.activeRegisterSummaries.map(\.id) == [oldest.id])
        #expect(overlay.selectedRegisterID == oldest.id)
        #expect(overlay.visibleRegisters.isEmpty)
    }
}
