import Foundation
import Testing

@testable import Put

struct OverlaySearchTests {
    private let base = CaptureTestSupport.baseTime
    private let historyID = PutboardIdentifiers.clipboardHistory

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
            putboardID: boardID ?? historyID,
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
        try store.savePutboard(.clipboardHistory(updatedAt: base))
        return store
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

    @Test func searchMatchesTextRichLinkFilesSourceAppAndIgnoresImageBytes() throws {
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
                putboardID: historyID,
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
                putboardID: historyID,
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
                putboardID: historyID,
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
                putboardID: historyID,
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
                putboardID: historyID,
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
                putboardID: historyID,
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

        let overlay = OverlayStore(store: store)
        overlay.markPresented()

        func visibleIDs(for query: String) -> [UUID] {
            overlay.searchQuery = query
            return overlay.visibleRegisters.map(\.id)
        }

        #expect(visibleIDs(for: "CAFE") == [text.id])
        #expect(visibleIDs(for: "resume") == [rich.id])
        #expect(visibleIDs(for: "unique-path") == [link.id])
        #expect(visibleIDs(for: "reference doc") == [referenced.id])
        #expect(visibleIDs(for: "copied report") == [copied.id])
        #expect(visibleIDs(for: "snapshot fallback") == [snapshotNamedFile.id])
        #expect(visibleIDs(for: "safari") == [sourceApp.id])
        #expect(visibleIDs(for: "hiddenocrtext").isEmpty)
        #expect(!image.matchesSearch("hidden"))
        #expect(overlay.emptyState == .noSearchResults)
    }

    @Test func searchIsScopedToActivePutboardPreservesOrderAndLeavesStateUntouched() throws {
        let store = try makeStore()
        let board = try store.createPutboard(name: "Other", color: .blue, at: base)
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

        let overlay = OverlayStore(store: store)
        overlay.markPresented()
        #expect(overlay.visibleRegisters.map(\.text) == ["Alpha One", "Beta", "Alphabet"])
        overlay.selectNext()
        #expect(overlay.selectedRegisterID == beta.id)

        let initialScrollToken = overlay.scrollToStartToken
        overlay.searchQuery = "ALPHA"
        #expect(overlay.visibleRegisters.map(\.id) == [newest.id, oldest.id])
        #expect(overlay.selectedRegisterID == beta.id)
        #expect(overlay.selectedRegister == nil)
        #expect(overlay.scrollToStartToken == initialScrollToken)

        overlay.searchQuery = "beta"
        #expect(overlay.visibleRegisters.map(\.text) == ["Beta"])
        #expect(overlay.selectedRegister?.text == "Beta")
        #expect(overlay.scrollToStartToken == initialScrollToken)

        overlay.searchQuery = "missing"
        #expect(overlay.visibleRegisters.isEmpty)
        #expect(overlay.selectedRegisterID == beta.id)
        #expect(overlay.emptyState == .noSearchResults)
        #expect(overlay.emptyState?.symbolName == "magnifyingglass")
        #expect(overlay.emptyState?.message == "No matching Registers.")
        #expect(overlay.scrollToStartToken == initialScrollToken)

        overlay.searchQuery = ""
        #expect(overlay.visibleRegisters.map(\.text) == ["Alpha One", "Beta", "Alphabet"])
        #expect(overlay.selectedRegister?.text == "Beta")
        #expect(overlay.scrollToStartToken == initialScrollToken)
        #expect(
            try store.registers(onPutboard: historyID).map(\.id)
                == [newest.id, beta.id, oldest.id]
        )
        overlay.selectNext()
        #expect(overlay.selectedRegister?.text == "Alphabet")
        overlay.selectPrevious()
        #expect(overlay.selectedRegister?.text == "Beta")

        overlay.searchQuery = "alpha"
        #expect(overlay.visibleRegisters.map(\.id) == [newest.id, oldest.id])
        let resetSearchToken = overlay.searchResetToken
        let resetScrollToken = overlay.scrollToStartToken
        overlay.selectPutboard(id: board.id)
        #expect(overlay.searchQuery.isEmpty)
        #expect(overlay.visibleRegisters.map(\.text) == ["Alpha Hidden"])
        #expect(overlay.selectedRegister?.text == "Alpha Hidden")
        #expect(overlay.searchResetToken > resetSearchToken)
        #expect(overlay.scrollToStartToken > resetScrollToken)
    }

    @Test func searchToggleClearEscapeAndDismissResetState() throws {
        let store = try makeStore()
        _ = try save(textRegister("Alpha Two", time: 2), in: store)
        let beta = try save(textRegister("Beta", time: 1), in: store)
        let emptyBoard = try store.createPutboard(name: "Empty", color: .gray, at: base)

        let overlay = OverlayStore(store: store)
        overlay.markPresented()
        #expect(overlay.emptyState == nil)
        overlay.selectNext()
        #expect(overlay.selectedRegisterID == beta.id)
        let unsearchedScrollToken = overlay.scrollToStartToken

        overlay.toggleSearch()
        #expect(overlay.isSearchExpanded)
        overlay.searchQuery = "beta"
        #expect(overlay.visibleRegisters.map(\.text) == ["Beta"])
        #expect(overlay.selectedRegisterID == beta.id)
        overlay.toggleSearch()
        #expect(!overlay.isSearchExpanded)
        #expect(overlay.searchQuery.isEmpty)
        #expect(overlay.visibleRegisters.count == 2)
        #expect(overlay.selectedRegister?.text == "Beta")
        #expect(overlay.scrollToStartToken == unsearchedScrollToken)

        overlay.toggleSearch()
        overlay.searchQuery = "alpha"
        overlay.markDismissed()
        #expect(!overlay.isSearchExpanded)
        #expect(overlay.searchQuery.isEmpty)
        #expect(overlay.selectedRegisterID == nil)
        #expect(overlay.emptyState == nil)

        overlay.markPresented()
        overlay.selectPutboard(id: emptyBoard.id)
        #expect(overlay.emptyState == .customPutboard)
        overlay.toggleSearch()
        overlay.searchQuery = "nothing"
        #expect(overlay.emptyState == .noSearchResults)
        overlay.searchQuery = ""
        #expect(overlay.emptyState == .customPutboard)

        let controller = makeController(store: overlay)
        overlay.selectPutboard(id: historyID)
        overlay.selectNext()
        #expect(overlay.selectedRegister?.text == "Beta")
        overlay.toggleSearch()
        overlay.searchQuery = "alpha"
        controller.handleEscape()
        #expect(overlay.searchQuery.isEmpty)
        #expect(!overlay.isSearchExpanded)
        #expect(overlay.isPresented)
        #expect(overlay.selectedRegister?.text == "Beta")
        controller.handleEscape()
        #expect(!overlay.isPresented)
        #expect(!overlay.isSearchExpanded)
        #expect(overlay.selectedRegisterID == nil)
    }

    @Test func deletingOrMovingWhileFilteredKeepsSelectionAndFallsBackToFullListNeighbor() throws {
        let store = try makeStore()
        let custom = try store.createPutboard(name: "Custom", color: .purple, at: base)
        let newest = try save(textRegister("Newest", time: 3), in: store)
        let middle = try save(textRegister("Middle", time: 2), in: store)
        let oldest = try save(textRegister("Oldest", time: 1), in: store)

        let overlay = OverlayStore(store: store)
        overlay.markPresented()
        overlay.selectNext()
        #expect(overlay.selectedRegisterID == middle.id)

        overlay.searchQuery = "newest"
        #expect(overlay.visibleRegisters.map(\.id) == [newest.id])
        try overlay.moveRegister(id: middle.id, to: custom.id)

        #expect(overlay.registers.map(\.text) == ["Newest", "Oldest"])
        #expect(overlay.selectedRegisterID == oldest.id)
        #expect(overlay.visibleRegisters.map(\.text) == ["Newest"])

        overlay.searchQuery = ""
        #expect(overlay.selectedRegister?.text == "Oldest")

        overlay.searchQuery = "newest"
        try overlay.deleteRegister(id: newest.id)
        #expect(overlay.registers.map(\.text) == ["Oldest"])
        #expect(overlay.selectedRegisterID == oldest.id)
        #expect(overlay.visibleRegisters.isEmpty)

        let secondStore = try makeStore()
        let alpha = try save(textRegister("Alpha", time: 3), in: secondStore)
        let beta = try save(textRegister("Beta", time: 2), in: secondStore)
        let gamma = try save(textRegister("Gamma", time: 1), in: secondStore)
        let secondOverlay = OverlayStore(store: secondStore)
        secondOverlay.markPresented()
        secondOverlay.selectNext()
        secondOverlay.selectNext()
        #expect(secondOverlay.selectedRegisterID == gamma.id)

        secondOverlay.searchQuery = "alpha"
        #expect(secondOverlay.visibleRegisters.map(\.id) == [alpha.id])
        try secondOverlay.deleteRegister(id: alpha.id)
        #expect(secondOverlay.registers.map(\.id) == [beta.id, gamma.id])
        #expect(secondOverlay.selectedRegisterID == gamma.id)

        secondOverlay.searchQuery = ""
        #expect(secondOverlay.selectedRegister?.text == "Gamma")
    }

    @Test func reloadWhileFilteredFallsBackToFullListNeighbor() throws {
        let store = try makeStore()
        _ = try save(textRegister("Newest", time: 3), in: store)
        let middle = try save(textRegister("Middle", time: 2), in: store)
        let oldest = try save(textRegister("Oldest", time: 1), in: store)

        let overlay = OverlayStore(store: store)
        overlay.markPresented()
        overlay.selectNext()
        #expect(overlay.selectedRegisterID == middle.id)
        overlay.searchQuery = "newest"
        #expect(overlay.visibleRegisters.map(\.text) == ["Newest"])

        try store.deleteRegister(id: middle.id)
        overlay.reloadRegisters()

        #expect(overlay.registers.map(\.text) == ["Newest", "Oldest"])
        #expect(overlay.selectedRegisterID == oldest.id)
        #expect(overlay.visibleRegisters.map(\.text) == ["Newest"])
    }
}
