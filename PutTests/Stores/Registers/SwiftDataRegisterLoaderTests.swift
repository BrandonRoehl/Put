import AppKit
import CoreGraphics
import Foundation
import SwiftData
import SwiftUI
import Testing

@testable import Put

struct SwiftDataRegisterLoaderTests {
    private let base = CaptureTestSupport.baseTime
    private let historyID = RegisterBinIdentifiers.clipboardHistory

    private func makeStore() throws -> SwiftDataPutStore {
        let store = try StorageFixtures.makeStore()
        try store.saveRegisterBin(.clipboardHistory(updatedAt: base))
        return store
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
        sourceAppBundleID: String? = nil
    ) -> RegisterSnapshot {
        let date = base.addingTimeInterval(time)
        return RegisterSnapshot(
            id: UUID(),
            registerBinID: historyID,
            kind: .text,
            text: text,
            sourceAppBundleID: sourceAppBundleID,
            sourceAppName: sourceApp,
            isSyncEligible: true,
            captureTime: date,
            entryTime: date,
            updatedAt: date
        )
    }

    @Test func summariesAreOrderedAndSearchUsesDerivedTextAcrossFields() async throws {
        let store = try makeStore()
        let oldest = try save(textRegister("Oldest", time: 1, sourceApp: "Notes"), in: store)
        let linkSnapshot = PasteboardSnapshot(items: [
            PasteboardItemSnapshot(representations: [
                PasteboardRepresentationSnapshot(
                    type: PasteboardTypeName.url,
                    data: Data("https://example.com/Unique-Path".utf8)
                )
            ])
        ])
        let link = try save(
            RegisterSnapshot(
                id: UUID(),
                registerBinID: historyID,
                kind: .link,
                snapshotPayload: try JSONEncoder().encode(linkSnapshot),
                isSyncEligible: true,
                captureTime: base.addingTimeInterval(2),
                entryTime: base.addingTimeInterval(2),
                updatedAt: base.addingTimeInterval(2)
            ),
            in: store
        )
        let metadata = LocalRegisterMetadata(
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
        let file = try save(
            RegisterSnapshot(
                id: UUID(),
                registerBinID: historyID,
                kind: .files,
                localMetadataPayload: try JSONEncoder().encode(metadata),
                isSyncEligible: false,
                captureTime: base.addingTimeInterval(3),
                entryTime: base.addingTimeInterval(3),
                updatedAt: base.addingTimeInterval(3)
            ),
            in: store
        )
        let newest = try save(textRegister("Café Newest", time: 4), in: store)
        let otherBoard = try store.createRegisterBin(name: "Other", color: .blue, at: base)
        let otherDate = base.addingTimeInterval(5)
        _ = try save(
            RegisterSnapshot(
                id: UUID(),
                registerBinID: otherBoard.id,
                kind: .text,
                text: "Other Board",
                captureTime: otherDate,
                entryTime: otherDate,
                updatedAt: otherDate
            ),
            in: store
        )

        let loader = SwiftDataRegisterLoader(container: store.container)
        let all = try await loader.summaries(onRegisterBin: historyID, matching: "")
        #expect(all.active.map(\.id) == [newest.id, file.id, link.id, oldest.id])
        #expect(all.visible.map(\.id) == [newest.id, file.id, link.id, oldest.id])

        let cafe = try await loader.summaries(onRegisterBin: historyID, matching: "CAFE")
        #expect(cafe.active.map(\.id) == [newest.id, file.id, link.id, oldest.id])
        #expect(cafe.visible.map(\.id) == [newest.id])

        let linkMatch = try await loader.summaries(
            onRegisterBin: historyID,
            matching: "unique-path"
        )
        #expect(linkMatch.visible.map(\.id) == [link.id])

        let fileMatch = try await loader.summaries(
            onRegisterBin: historyID,
            matching: "reference doc"
        )
        #expect(fileMatch.visible.map(\.id) == [file.id])

        let appMatch = try await loader.summaries(onRegisterBin: historyID, matching: "notes")
        #expect(appMatch.visible.map(\.id) == [oldest.id])
    }

    @Test func searchMatchesComposedDecomposedPunctuationAndTieBreakOrder() async throws {
        let store = try makeStore()
        let composed = try save(
            textRegister("Café 100% [x] Unique?", time: 6, sourceApp: "Notes"),
            in: store
        )
        let decomposed = try save(
            textRegister("Cafe\u{301} Decomposed", time: 5, sourceApp: "Café Source"),
            in: store
        )
        let linkSnapshot = PasteboardSnapshot(items: [
            PasteboardItemSnapshot(representations: [
                PasteboardRepresentationSnapshot(
                    type: PasteboardTypeName.url,
                    data: Data("https://example.com/Unique-Path?x=1&y=2".utf8)
                )
            ])
        ])
        let link = try save(
            RegisterSnapshot(
                id: UUID(),
                registerBinID: historyID,
                kind: .link,
                snapshotPayload: try JSONEncoder().encode(linkSnapshot),
                isSyncEligible: true,
                captureTime: base.addingTimeInterval(4),
                entryTime: base.addingTimeInterval(4),
                updatedAt: base.addingTimeInterval(4)
            ),
            in: store
        )
        let metadata = LocalRegisterMetadata(
            storageMode: .reference,
            files: [
                FileReferenceMetadata(
                    itemIndex: 0,
                    representationIndex: 0,
                    elementIndex: 0,
                    displayName: "Re\u{301}sume\u{301}.PDF",
                    originalPath: "/tmp/Resume.pdf",
                    kind: .securityScopedBookmark(Data())
                )
            ]
        )
        let file = try save(
            RegisterSnapshot(
                id: UUID(),
                registerBinID: historyID,
                kind: .files,
                localMetadataPayload: try JSONEncoder().encode(metadata),
                isSyncEligible: false,
                captureTime: base.addingTimeInterval(3),
                entryTime: base.addingTimeInterval(3),
                updatedAt: base.addingTimeInterval(3)
            ),
            in: store
        )
        let tieLowID = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
        let tieHighID = UUID(uuidString: "00000000-0000-0000-0000-000000000002")!
        let tieDate = base.addingTimeInterval(1)
        _ = try save(
            RegisterSnapshot(
                id: tieHighID,
                registerBinID: historyID,
                kind: .text,
                text: "Tie Match High",
                isSyncEligible: true,
                captureTime: tieDate,
                entryTime: tieDate,
                updatedAt: tieDate
            ),
            in: store
        )
        _ = try save(
            RegisterSnapshot(
                id: tieLowID,
                registerBinID: historyID,
                kind: .text,
                text: "Tie match Low",
                isSyncEligible: true,
                captureTime: tieDate,
                entryTime: tieDate,
                updatedAt: tieDate
            ),
            in: store
        )

        let loader = SwiftDataRegisterLoader(container: store.container)
        let all = try await loader.summaries(onRegisterBin: historyID, matching: "")
        #expect(
            all.active.map(\.id) == [
                composed.id, decomposed.id, link.id, file.id, tieLowID, tieHighID,
            ]
        )
        #expect(all.visible == all.active)

        let cafe = try await loader.summaries(onRegisterBin: historyID, matching: "CAFE")
        #expect(cafe.visible.map(\.id) == [composed.id, decomposed.id])
        #expect(cafe.active.map(\.id) == all.active.map(\.id))

        let decomposedQuery = try await loader.summaries(
            onRegisterBin: historyID,
            matching: "cafe\u{301}"
        )
        #expect(decomposedQuery.visible.map(\.id) == [composed.id, decomposed.id])

        let punctuation = try await loader.summaries(
            onRegisterBin: historyID,
            matching: "100% [x] unique?"
        )
        #expect(punctuation.visible.map(\.id) == [composed.id])
        let percent = try await loader.summaries(onRegisterBin: historyID, matching: "%")
        #expect(percent.visible.map(\.id) == [composed.id])
        let brackets = try await loader.summaries(onRegisterBin: historyID, matching: "[x]")
        #expect(brackets.visible.map(\.id) == [composed.id])

        let linkMatch = try await loader.summaries(
            onRegisterBin: historyID,
            matching: "unique-path?x=1&y=2"
        )
        #expect(linkMatch.visible.map(\.id) == [link.id])

        let fileMatch = try await loader.summaries(
            onRegisterBin: historyID,
            matching: "re\u{301}sume\u{301}.pdf"
        )
        #expect(fileMatch.visible.map(\.id) == [file.id])

        let sourceMatch = try await loader.summaries(
            onRegisterBin: historyID,
            matching: "cafe\u{301} source"
        )
        #expect(sourceMatch.visible.map(\.id) == [decomposed.id])

        let tieMatch = try await loader.summaries(onRegisterBin: historyID, matching: "tie match")
        #expect(tieMatch.visible.map(\.id) == [tieLowID, tieHighID])
    }

    @Test func searchedSummariesFetchOnlyLightweightIdentities() async throws {
        let store = try makeStore()
        let matching = try save(
            textRegister("Needle Match", time: 3, sourceApp: "Notes"),
            in: store
        )
        let other = try save(textRegister("Other", time: 2), in: store)
        _ = try save(textRegister("Third", time: 1), in: store)
        let fetches = RegisterFetchRecorder()
        let loader = SwiftDataRegisterLoader(
            container: store.container,
            fetchObserver: { fetches.record($0) }
        )

        let unsearched = try await loader.summaries(onRegisterBin: historyID, matching: "")
        let unsearchedSummaries = fetches.observations.filter {
            if case .summaries = $0.purpose { return true }
            return false
        }
        #expect(unsearchedSummaries.count == 1)
        #expect(unsearchedSummaries.first?.properties == ["id", "entryTime"])
        #expect(unsearched.active.count == 3)

        let searched = try await loader.summaries(onRegisterBin: historyID, matching: "needle")
        #expect(searched.visible.map(\.id) == [matching.id])
        #expect(searched.active.map(\.id).contains(other.id))
        let searchedFetches = fetches.observations.filter {
            if case .summaries(let query) = $0.purpose { return query == "needle" }
            return false
        }
        #expect(searchedFetches.count == 2)
        #expect(searchedFetches.allSatisfy { $0.properties == ["id", "entryTime"] })
        #expect(
            searchedFetches.allSatisfy { observation in
                let properties = observation.properties ?? []
                return !properties.contains("searchableText")
                    && !properties.contains("snapshotPayload")
                    && !properties.contains("localPayload")
                    && !properties.contains("localMetadataPayload")
            }
        )
        #expect(searchedFetches.map(\.resultCount) == [3, 1])
    }

    @Test func largeIdentityFixtureAvoidsMaterializingSearchableText() async throws {
        let store = try makeStore()
        let count = 100_000
        let targetIndex = 54_321
        let targetID = UUID(uuidString: "00000000-0000-0000-0000-000000054321")!
        let context = store.context
        for index in 0..<count {
            let date = base.addingTimeInterval(Double(index) * 0.001)
            context.insert(
                Register(
                    id: index == targetIndex ? targetID : UUID(),
                    registerBinID: historyID,
                    kindRawValue: RegisterKind.text.rawValue,
                    text: nil,
                    searchableText: index == targetIndex
                        ? "Unique Scale Needle"
                        : "Scale Row \(index)",
                    isSyncEligible: true,
                    captureTime: date,
                    entryTime: date,
                    updatedAt: date
                )
            )
        }
        try context.save()

        let fetches = RegisterFetchRecorder()
        let loader = SwiftDataRegisterLoader(
            container: store.container,
            fetchObserver: { fetches.record($0) }
        )
        let result = try await loader.summaries(
            onRegisterBin: historyID,
            matching: "unique scale needle"
        )

        #expect(result.visible.map(\.id) == [targetID])
        #expect(result.active.count == count)
        let summaryFetches = fetches.observations.filter {
            if case .summaries = $0.purpose { return true }
            return false
        }
        #expect(summaryFetches.count == 2)
        #expect(summaryFetches.allSatisfy { $0.properties == ["id", "entryTime"] })
        #expect(summaryFetches.map(\.resultCount) == [count, 1])
    }

    @Test func movingLegacyRegisterPreservesSearchableText() async throws {
        let store = try makeStore()
        let board = try store.createRegisterBin(name: "Custom", color: .green, at: base)
        let registerID = UUID()
        let snapshot = PasteboardSnapshot.plainText("Moved Legacy Needle")
        store.context.insert(
            Register(
                id: registerID,
                registerBinID: historyID,
                kindRawValue: RegisterKind.text.rawValue,
                text: "Moved Legacy Needle",
                snapshotPayload: try JSONEncoder().encode(snapshot),
                searchableText: nil,
                isSyncEligible: true,
                captureTime: base,
                entryTime: base,
                updatedAt: base
            )
        )
        try store.context.save()

        let loader = SwiftDataRegisterLoader(container: store.container)
        _ = try await loader.summaries(onRegisterBin: historyID, matching: "")
        _ = try store.moveRegister(id: registerID, toRegisterBin: board.id, at: base)

        let moved = try await loader.summaries(onRegisterBin: board.id, matching: "moved legacy")
        #expect(moved.visible.map(\.id) == [registerID])
    }

    @Test func savingRegistersPersistsDerivedSearchText() throws {
        let store = try makeStore()
        let register = try save(
            textRegister("Persisted Needle", time: 1, sourceApp: "Finder"),
            in: store
        )
        let model = try #require(try store.fetchRegister(id: register.id))
        let searchText = try #require(model.searchableText)
        #expect(searchText.contains("Persisted Needle"))
        #expect(searchText.contains("Finder"))
    }

    @Test func loadingSnapshotsIsLimitedToRequestedIDsAndBuildsPresentation() async throws {
        let store = try makeStore()
        let first = try save(
            textRegister(
                "First",
                time: 3,
                sourceAppBundleID: "com.apple.finder"
            ),
            in: store
        )
        let second = try save(textRegister("Second", time: 2), in: store)
        _ = try save(textRegister("Third", time: 1), in: store)

        let loader = SwiftDataRegisterLoader(container: store.container)
        let loaded = try await loader.loadRegisters(ids: [first.id, second.id])
        #expect(Set(loaded.map(\.snapshot.id)) == Set([first.id, second.id]))
        let firstLoaded = try #require(loaded.first { $0.snapshot.id == first.id })
        #expect(firstLoaded.presentation.sourceAppIcon.image.size.width > 0)
        let secondLoaded = try #require(loaded.first { $0.snapshot.id == second.id })
        #expect(secondLoaded.presentation.metadata.kindLabel == "Text")
        #expect(secondLoaded.presentation.metadata.footerText == "6 characters")
        #expect(secondLoaded.presentation.captureTimeText.isEmpty == false)

        let onDemand = try #require(try await loader.loadRegisters(ids: [first.id]).first)
        #expect(onDemand.snapshot.text == "First")
        #expect(onDemand.presentation.metadata.kindLabel == "Text")

        let snapshotOnly = try #require(try await loader.loadSnapshot(id: first.id))
        #expect(snapshotOnly == first)
        #expect(try await loader.loadSnapshot(id: UUID()) == nil)
    }

    @Test func snapshotOnlyLoadPreservesCompleteLocalOnlyRegister() async throws {
        let store = try makeStore()
        let pasteboard = PasteboardSnapshot(items: [
            PasteboardItemSnapshot(representations: [
                PasteboardRepresentationSnapshot(
                    type: "com.example.opaque",
                    data: Data([1, 2, 3])
                ),
                PasteboardRepresentationSnapshot(
                    type: PasteboardTypeName.png,
                    data: Data([0x89, 0x50, 0x4E, 0x47])
                ),
                PasteboardRepresentationSnapshot(
                    type: PasteboardTypeName.utf8PlainText,
                    data: Data("first".utf8)
                ),
            ]),
            PasteboardItemSnapshot(representations: [
                PasteboardRepresentationSnapshot(
                    type: PasteboardTypeName.utf8PlainText,
                    data: Data("second".utf8)
                ),
                PasteboardRepresentationSnapshot(
                    type: PasteboardTypeName.rtf,
                    data: Data("rtf".utf8)
                ),
            ]),
        ])
        let metadata = LocalRegisterMetadata(
            storageMode: .reference,
            files: [
                FileReferenceMetadata(
                    itemIndex: 0,
                    representationIndex: 0,
                    elementIndex: 0,
                    displayName: "doc.pdf",
                    originalPath: "/tmp/doc.pdf",
                    kind: .securityScopedBookmark(Data("bookmark".utf8))
                )
            ]
        )
        let register = RegisterSnapshot(
            id: UUID(),
            registerBinID: historyID,
            kind: .image,
            text: "first\nsecond",
            sourceAppBundleID: "com.example.app",
            sourceAppName: "Example",
            snapshotPayload: try JSONEncoder().encode(pasteboard),
            localPayload: Data([9, 8, 7]),
            localMetadataPayload: try JSONEncoder().encode(metadata),
            isSyncEligible: false,
            captureTime: base,
            entryTime: base,
            updatedAt: base
        )
        let saved = try save(register, in: store)
        let loader = SwiftDataRegisterLoader(container: store.container)

        let loaded = try #require(try await loader.loadSnapshot(id: saved.id))
        #expect(loaded == saved)
        let restored = try #require(loaded.capturedSnapshot)
        #expect(restored == pasteboard)
        #expect(restored.items.map(\.representations.count) == [3, 2])
        #expect(restored.plainTextProjection == "first\nsecond")
        #expect(loaded.localPayload == Data([9, 8, 7]))
        #expect(loaded.localMetadata == metadata)
        #expect(loaded.localFileReferences.map(\.displayName) == ["doc.pdf"])
        #expect(!loaded.isSyncEligible)
    }

    @Test func snapshotCommitHealthRevalidatesReferencedFilesOnEveryCall() async throws {
        let store = try makeStore()
        let harness = try FileCaptureHarness(store: store)
        let root = try FileTestFixtures.makeTempDirectory()
        let file = try FileTestFixtures.writeFile("doc.txt", in: root)
        let outcome = try #require(
            await harness.copySnapshot(FileTestFixtures.snapshot(files: [file]))
        )
        let registerID = try #require(outcome.registerID)
        let loader = SwiftDataRegisterLoader(
            container: store.container,
            fileReferences: harness.fileReferences
        )
        let snapshot = try #require(try await loader.loadSnapshot(id: registerID))
        #expect(snapshot.localFileReferences.count == 1)
        #expect(await loader.canCommit(snapshot))

        try FileManager.default.removeItem(at: file)
        #expect(!(await loader.canCommit(snapshot)))

        _ = try FileTestFixtures.writeFile("doc.txt", in: root)
        #expect(await loader.canCommit(snapshot))
    }

    @Test func missingReferencesAreComputedForLoadedSnapshots() async throws {
        let store = try StorageFixtures.makeStore()
        try store.saveRegisterBin(.clipboardHistory(updatedAt: base))
        let harness = try FileCaptureHarness(store: store)
        let root = try FileTestFixtures.makeTempDirectory()
        let file = try FileTestFixtures.writeFile("doc.txt", in: root)
        let outcome = try #require(
            await harness.copySnapshot(FileTestFixtures.snapshot(files: [file]))
        )
        let registerID = try #require(outcome.registerID)
        try FileManager.default.removeItem(at: file)

        let loader = SwiftDataRegisterLoader(
            container: store.container,
            fileReferences: harness.fileReferences
        )
        let loaded = try await loader.loadRegisters(ids: [registerID])
        let register = try #require(loaded.first)
        #expect(register.presentation.missingReferences.map(\.displayName) == ["doc.txt"])
        #expect(register.presentation.metadata.hasMissingReference)
    }

    @Test func legacyRowsWithMissingSearchTextAreBackfilledInBackground() async throws {
        let store = try makeStore()
        let registerID = UUID()
        let snapshot = PasteboardSnapshot.plainText("Legacy Backfill Needle")
        let payload = try JSONEncoder().encode(snapshot)
        let model = Register(
            id: registerID,
            registerBinID: historyID,
            kindRawValue: RegisterKind.text.rawValue,
            text: "Legacy Backfill Needle",
            snapshotPayload: payload,
            searchableText: nil,
            isSyncEligible: true,
            captureTime: base,
            entryTime: base,
            updatedAt: base
        )
        store.context.insert(model)
        try store.context.save()

        let loader = SwiftDataRegisterLoader(container: store.container)
        let matching = try await loader.summaries(onRegisterBin: historyID, matching: "backfill")
        #expect(matching.visible.map(\.id) == [registerID])
    }

    @Test func imageAndRichTextPresentationDecodingHappensOffMain() throws {
        let register = RegisterSnapshot(
            id: UUID(),
            registerBinID: historyID,
            kind: .image,
            snapshotPayload: try JSONEncoder().encode(
                PasteboardSnapshot(items: [
                    PasteboardItemSnapshot(representations: [
                        PasteboardRepresentationSnapshot(
                            type: PasteboardTypeName.png,
                            data: Self.onePixelPNG()

                        )
                    ])
                ])
            ),
            captureTime: base,
            entryTime: base
        )
        let loaded = RegisterCardPresentationBuilder.make(
            register: register,
            missingReferences: []
        )
        #expect(loaded.presentation.image != nil)
        #expect(loaded.presentation.metadata.template == .image)

        let richData = try #require(
            RichTextCodec.encode(
                NSAttributedString(string: "Hello rich"),
                type: .rtf
            )
        )
        let rich = RegisterSnapshot(
            id: UUID(),
            registerBinID: historyID,
            kind: .richText,
            snapshotPayload: try JSONEncoder().encode(
                PasteboardSnapshot(items: [
                    PasteboardItemSnapshot(representations: [
                        PasteboardRepresentationSnapshot(
                            type: PasteboardTypeName.rtf,
                            data: richData
                        )
                    ])
                ])
            ),
            captureTime: base,
            entryTime: base
        )
        let loadedRich = RegisterCardPresentationBuilder.make(
            register: rich,
            missingReferences: []
        )
        #expect(loadedRich.presentation.richText != nil)
        let richString = loadedRich.presentation.richText.map { String($0.characters) } ?? ""
        #expect(richString.contains("Hello"))
    }

    private static func onePixelPNG() -> Data {
        let width = 1
        let height = 1
        let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        context.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let image = context.makeImage()!
        let rep = NSBitmapImageRep(cgImage: image)
        return rep.representation(using: .png, properties: [:])!
    }
}
