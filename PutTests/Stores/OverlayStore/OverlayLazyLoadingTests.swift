import Foundation
import SwiftData
import Testing

@testable import Put

struct OverlayLazyLoadingTests {
    private func summary(_ id: UUID) -> RegisterSummary {
        RegisterSummary(id: id)
    }

    private func loadedRegister(
        id: UUID,
        text: String,
        missingReferences: [MissingFileReference] = []
    ) -> LoadedRegister {
        let snapshot = RegisterSnapshot(
            id: id,
            registerBinID: RegisterBinIdentifiers.clipboardHistory,
            kind: .text,
            text: text,
            isSyncEligible: true,
            captureTime: Date(timeIntervalSince1970: 100),
            entryTime: Date(timeIntervalSince1970: 100),
            updatedAt: Date(timeIntervalSince1970: 100)
        )
        return RegisterCardPresentationBuilder.make(
            register: snapshot,
            missingReferences: missingReferences
        )
    }

    @Test func preparesVisibleViewportRegistersWithBoundedOverscan() async throws {
        let ids = (0..<5).map { _ in UUID() }
        let summaries = ids.map(summary)
        let texts = ["A", "B", "C", "D", "E"]
        var keyed: [UUID: LoadedRegister] = [:]
        for (index, id) in ids.enumerated() {
            keyed[id] = loadedRegister(id: id, text: texts[index])
        }
        let loader = FakeRegisterLoader(active: summaries, loaded: keyed)
        let overlay = OverlayStore(loader: loader)
        overlay.markPresented()
        await overlay.waitForPendingSummaryLoad()

        #expect(overlay.visibleRegisterSummaries.map(\.id) == ids)
        #expect(overlay.selectedRegisterID == ids[0])
        #expect(await loader.summaryRequests.count == 1)
        #expect(await loader.summaryRequests.first?.query == "")
        #expect(await loader.batchRequests.isEmpty)
        #expect(overlay.loadedRegister(for: ids[0]) == nil)

        await overlay.setVisibleRange(0..<2)
        #expect(overlay.visibleRegisterIndexRange == 0..<2)
        #expect(overlay.preparedRegisterIndexRange == 0..<3)
        #expect(overlay.loadedRegister(for: ids[0])?.snapshot.text == "A")
        #expect(overlay.loadedRegister(for: ids[1])?.snapshot.text == "B")
        #expect(overlay.loadedRegister(for: ids[2])?.snapshot.text == "C")
        #expect(overlay.loadedRegister(for: ids[0])?.presentation.metadata.kindLabel == "Text")
        #expect(overlay.loadedRegister(for: ids[1])?.presentation.metadata.footerText == "1 characters")
        #expect(overlay.loadedRegister(for: ids[3]) == nil)
        #expect(await loader.batchRequests.last == [ids[0], ids[1], ids[2]])
        #expect(await loader.presentationBuilds == 3)

        await overlay.setVisibleRange(2..<4)
        #expect(overlay.visibleRegisterIndexRange == 2..<4)
        #expect(overlay.preparedRegisterIndexRange == 1..<5)
        #expect(overlay.loadedRegister(for: ids[0]) == nil)
        #expect(overlay.loadedRegister(for: ids[1])?.snapshot.text == "B")
        #expect(overlay.loadedRegister(for: ids[2])?.snapshot.text == "C")
        #expect(overlay.loadedRegister(for: ids[3])?.snapshot.text == "D")
        #expect(overlay.loadedRegister(for: ids[4])?.snapshot.text == "E")
        #expect(await loader.batchRequests.last == [ids[3], ids[4]])
        #expect(await loader.presentationBuilds == 5)

        await overlay.setVisibleRange(1..<3)
        #expect(overlay.visibleRegisterIndexRange == 1..<3)
        #expect(overlay.preparedRegisterIndexRange == 0..<4)
        #expect(overlay.loadedRegister(for: ids[1])?.snapshot.text == "B")
        #expect(overlay.loadedRegister(for: ids[2])?.snapshot.text == "C")
        #expect(overlay.loadedRegister(for: ids[0])?.snapshot.text == "A")
        #expect(overlay.loadedRegister(for: ids[3])?.snapshot.text == "D")
        #expect(overlay.loadedRegister(for: ids[4]) == nil)
        #expect(await loader.batchRequests.last == [ids[0]])
        #expect(await loader.presentationBuilds == 6)
        #expect(await loader.singleSnapshotRequests.isEmpty)
    }

    @Test func reloadPreparesTheViewportReachedWhileTheReplacementIsLoading() async {
        let ids = (0..<6).map { _ in UUID() }
        let gate = RegisterGenerationGate(holding: [3])
        let loader = FakeRegisterLoader(
            active: ids.map(summary),
            loaded: Dictionary(uniqueKeysWithValues: ids.enumerated().map { index, id in
                (id, loadedRegister(id: id, text: "R\(index)"))
            }),
            batchGate: gate
        )
        let overlay = OverlayStore(loader: loader)
        let width = OverlayLayout.registerCardWidth
        overlay.updateViewportGeometry(offset: 0, width: width)
        overlay.markPresented()
        await overlay.waitForPendingSummaryLoad()

        let revision = overlay.displayedRevision
        await loader.replaceActive(Array(ids.prefix(3)).map(summary))
        overlay.reloadRegisters()
        await gate.waitUntilHeld(3)

        let offset = 4 * (width + OverlayLayout.registerCardSpacing)
            + OverlayLayout.registerStripHorizontalPadding
        overlay.updateViewportGeometry(offset: offset, width: width)
        await overlay.setVisibleRange(4..<5)
        #expect(overlay.displayedRevision == revision)
        #expect(overlay.visibleRegisterSummaries.map(\.id) == ids)

        await gate.release(3)
        await overlay.waitForPendingSummaryLoad()

        #expect(overlay.displayedRevision == revision + 1)
        #expect(overlay.visibleRegisterSummaries.map(\.id) == Array(ids.prefix(3)))
        #expect(overlay.visibleRegisterIndexRange == 2..<3)
        #expect(overlay.displayedRegister(for: ids[2])?.snapshot.text == "R2")
        #expect(overlay.loadedRegister(for: ids[0]) == nil)
        #expect(await loader.batchRequests == [[ids[0]], [ids[1]], [ids[0]], [ids[2]], [ids[1]]])
    }

    @Test func reloadKeepsTheSelectionMadeWhileTheReplacementIsLoading() async {
        let ids = (0..<3).map { _ in UUID() }
        let gate = RegisterGenerationGate(holding: [3])
        let loader = FakeRegisterLoader(
            active: ids.map(summary),
            loaded: Dictionary(uniqueKeysWithValues: ids.enumerated().map { index, id in
                (id, loadedRegister(id: id, text: "R\(index)"))
            }),
            batchGate: gate
        )
        let overlay = OverlayStore(loader: loader)
        overlay.updateViewportGeometry(offset: 0, width: 500)
        overlay.markPresented()
        await overlay.waitForPendingSummaryLoad()

        overlay.reloadRegisters()
        await gate.waitUntilHeld(3)
        overlay.extendSelectionNext()
        #expect(overlay.selectedRegisterID == ids[1])
        #expect(overlay.selectedRegisterIDs == Set(ids.prefix(2)))

        await gate.release(3)
        await overlay.waitForPendingSummaryLoad()

        #expect(overlay.selectedRegisterID == ids[1])
        #expect(overlay.selectedRegisterIDs == Set(ids.prefix(2)))
    }

    @Test func reloadPreparesTheMovedFocusedRegisterWhereTheStripWillRevealIt() async {
        let ids = (0..<4).map { _ in UUID() }
        let loader = FakeRegisterLoader(
            active: Array(ids.prefix(3)).map(summary),
            loaded: Dictionary(uniqueKeysWithValues: ids.enumerated().map { index, id in
                (id, loadedRegister(id: id, text: "R\(index)"))
            })
        )
        let overlay = OverlayStore(loader: loader)
        overlay.updateViewportGeometry(offset: 0, width: OverlayLayout.registerCardWidth)
        overlay.markPresented()
        await overlay.waitForPendingSummaryLoad()

        await loader.replaceActive([ids[3], ids[1], ids[0], ids[2]].map(summary))
        overlay.reloadRegisters()
        await overlay.waitForPendingSummaryLoad()

        #expect(overlay.selectedRegisterID == ids[0])
        #expect(overlay.visibleRegisterIndexRange == 1..<3)
        #expect(overlay.displayedRegister(for: ids[0])?.snapshot.text == "R0")
        #expect(await loader.batchRequests == [[ids[0]], [ids[1]], [ids[1], ids[0]], [ids[3], ids[2]]])
    }

    @Test func rapidViewportRangesCoalesceOverlappingInflightIDs() async throws {
        let ids = (0..<5).map { _ in UUID() }
        let (a, b, c) = (ids[0], ids[1], ids[2])
        let gate = RegisterGenerationGate()
        let loader = FakeRegisterLoader(
            active: ids.map(summary),
            loaded: Dictionary(uniqueKeysWithValues: ids.enumerated().map { index, id in
                (id, loadedRegister(id: id, text: "R\(index)"))
            }),
            batchGate: gate
        )
        let overlay = OverlayStore(loader: loader)
        overlay.markPresented()
        await overlay.waitForPendingSummaryLoad()

        let first = Task { await overlay.setVisibleRange(0..<1) }
        await gate.waitUntilHeld(1)
        let second = Task { await overlay.setVisibleRange(1..<2) }
        await gate.waitUntilHeld(2)
        let requests = await loader.batchRequests
        await gate.release(1)
        await gate.release(2)
        await first.value
        await second.value

        #expect(requests == [[a, b], [c]])
        #expect(overlay.loadedRegister(for: a)?.snapshot.text == "R0")
        #expect(overlay.loadedRegister(for: b)?.snapshot.text == "R1")
        #expect(overlay.loadedRegister(for: c)?.snapshot.text == "R2")
        #expect(await loader.batchRequests == requests)
    }

    @Test func returningToAnInflightRangeCancelsObsoleteWorkWithoutDuplicateReads() async throws {
        let ids = (0..<4).map { _ in UUID() }
        let (a, b, c, d) = (ids[0], ids[1], ids[2], ids[3])
        let gate = RegisterGenerationGate()
        let loader = FakeRegisterLoader(
            active: ids.map(summary),
            loaded: Dictionary(uniqueKeysWithValues: ids.enumerated().map { index, id in
                (id, loadedRegister(id: id, text: "R\(index)"))
            }),
            batchGate: gate
        )
        let overlay = OverlayStore(loader: loader)
        overlay.markPresented()
        await overlay.waitForPendingSummaryLoad()

        let firstA = Task { await overlay.setVisibleRange(0..<1) }
        await gate.waitUntilHeld(1)
        let rangeB = Task { await overlay.setVisibleRange(3..<4) }
        await gate.waitUntilHeld(2)
        let latestA = Task { await overlay.setVisibleRange(0..<1) }
        await gate.waitUntilCancelled(2)
        await gate.release(1)
        await gate.release(2)
        await firstA.value
        await rangeB.value
        await latestA.value

        #expect(await loader.batchRequests == [[a, b], [c, d]])
        #expect(await loader.batchCancellationStates[1] == true)
        #expect(await loader.batchCancellationStates[2] == true)
        #expect(overlay.loadedRegister(for: a)?.snapshot.text == "R0")
        #expect(overlay.loadedRegister(for: b)?.snapshot.text == "R1")
        #expect(overlay.loadedRegister(for: c) == nil)
        #expect(overlay.loadedRegister(for: d) == nil)
    }

    @Test func cancelledSharedReadRetriesAfterItFinishes() async throws {
        let ids = (0..<4).map { _ in UUID() }
        let (a, b, c, d) = (ids[0], ids[1], ids[2], ids[3])
        let gate = RegisterGenerationGate(holding: [1, 2])
        let loader = FakeRegisterLoader(
            active: ids.map(summary),
            loaded: Dictionary(uniqueKeysWithValues: ids.enumerated().map { index, id in
                (id, loadedRegister(id: id, text: "R\(index)"))
            }),
            batchGate: gate,
            throwsOnCancellation: true
        )
        let overlay = OverlayStore(loader: loader)
        overlay.markPresented()
        await overlay.waitForPendingSummaryLoad()

        let firstA = Task { await overlay.setVisibleRange(0..<1) }
        await gate.waitUntilHeld(1)
        let rangeB = Task { await overlay.setVisibleRange(3..<4) }
        await gate.waitUntilHeld(2)
        let latestA = Task { await overlay.setVisibleRange(0..<1) }
        await gate.waitUntilCancelled(2)
        await gate.release(1)
        await gate.release(2)
        await firstA.value
        await rangeB.value
        await latestA.value

        let thirdStart = try #require(await loader.batchStartEvents[3])
        let firstFinish = try #require(await loader.batchFinishEvents[1])
        #expect(await loader.batchRequests == [[a, b], [c, d], [a, b]])
        #expect(thirdStart > firstFinish)
        #expect(overlay.loadedRegister(for: a)?.snapshot.text == "R0")
        #expect(overlay.loadedRegister(for: b)?.snapshot.text == "R1")
        #expect(overlay.loadedRegister(for: c) == nil)
        #expect(overlay.loadedRegister(for: d) == nil)
    }

    @Test func scrollingOneCardReusesOverscanAndEvictsDistantRegisters() async throws {
        let ids = (0..<6).map { _ in UUID() }
        let loader = FakeRegisterLoader(
            active: ids.map(summary),
            loaded: Dictionary(uniqueKeysWithValues: ids.enumerated().map { index, id in
                (id, loadedRegister(id: id, text: "R\(index)"))
            })
        )
        let overlay = OverlayStore(loader: loader)
        overlay.markPresented()
        await overlay.waitForPendingSummaryLoad()

        await overlay.setVisibleRange(0..<2)
        #expect(await loader.batchRequests == [[ids[0], ids[1], ids[2]]])
        #expect(await loader.presentationBuilds == 3)

        await overlay.setVisibleRange(1..<3)
        #expect(overlay.preparedRegisterIndexRange == 0..<4)
        #expect(await loader.batchRequests.last == [ids[3]])
        #expect(await loader.batchRequests.count == 2)
        #expect(await loader.presentationBuilds == 4)
        for id in ids[0...3] {
            #expect(overlay.loadedRegister(for: id) != nil)
        }

        await overlay.setVisibleRange(2..<4)
        #expect(overlay.preparedRegisterIndexRange == 1..<5)
        #expect(overlay.loadedRegister(for: ids[0]) == nil)
        #expect(await loader.batchRequests.last == [ids[4]])
        #expect(await loader.presentationBuilds == 5)
        for id in ids[1...4] {
            #expect(overlay.loadedRegister(for: id) != nil)
        }

        await overlay.setVisibleRange(3..<5)
        #expect(overlay.preparedRegisterIndexRange == 2..<6)
        #expect(overlay.loadedRegister(for: ids[1]) == nil)
        #expect(await loader.batchRequests.last == [ids[5]])
        #expect(await loader.presentationBuilds == 6)
        #expect(await loader.batchRequests == [
            [ids[0], ids[1], ids[2]],
            [ids[3]],
            [ids[4]],
            [ids[5]],
        ])
    }

    @Test func overscanClampsWithinSearchResultsAndRegisterBinBoundaries() async throws {
        let (a, b, c, d) = (UUID(), UUID(), UUID(), UUID())
        let otherBoardID = UUID()
        let (x, y, z) = (UUID(), UUID(), UUID())
        let loader = FakeRegisterLoader(
            active: [summary(a), summary(b), summary(c), summary(d)],
            summariesByRegisterBin: [otherBoardID: [summary(x), summary(y), summary(z)]],
            searchResults: ["bc": [summary(b), summary(c)]],
            loaded: Dictionary(uniqueKeysWithValues: [a, b, c, d, x, y, z].enumerated().map {
                index, id in
                (id, loadedRegister(id: id, text: "R\(index)"))
            })
        )
        let overlay = OverlayStore(loader: loader)
        overlay.markPresented()
        await overlay.waitForPendingSummaryLoad()

        overlay.searchQuery = "bc"
        await overlay.waitForPendingSummaryLoad()
        await overlay.setVisibleRange(0..<1)
        #expect(overlay.preparedRegisterIndexRange == 0..<2)
        #expect(await loader.batchRequests == [[b, c]])
        #expect(overlay.loadedRegister(for: b) != nil)
        #expect(overlay.loadedRegister(for: c) != nil)
        #expect(overlay.loadedRegister(for: a) == nil)
        #expect(overlay.loadedRegister(for: d) == nil)

        overlay.setRegisterBins([
            .clipboardHistory(),
            RegisterBinSnapshot(id: otherBoardID, name: "Other"),
        ])
        overlay.selectRegisterBin(id: otherBoardID)
        await overlay.waitForPendingSummaryLoad()
        await overlay.setVisibleRange(1..<2)
        #expect(overlay.visibleRegisterSummaries.map(\.id) == [x, y, z])
        #expect(overlay.preparedRegisterIndexRange == 0..<3)
        #expect(await loader.batchRequests.last == [x, y, z])
        #expect(overlay.loadedRegister(for: b) == nil)
        #expect(overlay.loadedRegister(for: c) == nil)
    }

    @Test func offscreenActionsOutsidePreparedWindowLoadSnapshotsOnDemand() async throws {
        let ids = (0..<6).map { _ in UUID() }
        let loader = FakeRegisterLoader(
            active: ids.map(summary),
            loaded: Dictionary(uniqueKeysWithValues: ids.enumerated().map { index, id in
                (id, loadedRegister(id: id, text: "R\(index)"))
            })
        )
        var committed: [UUID] = []
        let overlay = OverlayStore(loader: loader)
        overlay.onCommit = { committed.append($0.id) }
        overlay.markPresented()
        await overlay.waitForPendingSummaryLoad()
        await overlay.setVisibleRange(0..<2)
        #expect(overlay.preparedRegisterIndexRange == 0..<3)
        #expect(await loader.presentationBuilds == 3)

        for _ in 0..<3 {
            overlay.selectNext()
        }
        let selected = await overlay.commitSelectedLazily()
        let quickPasted = await overlay.quickPasteLazily(slot: 5)
        let card = await overlay.commitLazily(registerID: ids[5])

        #expect(selected?.id == ids[3])
        #expect(quickPasted?.id == ids[4])
        #expect(card?.id == ids[5])
        #expect(committed == [ids[3], ids[4], ids[5]])
        #expect(await loader.singleSnapshotRequests == [ids[3], ids[4], ids[5]])
        #expect(await loader.healthChecks == [ids[3], ids[4], ids[5]])
        #expect(await loader.batchRequests.count == 1)
        #expect(await loader.presentationBuilds == 3)
        #expect(overlay.loadedRegister(for: ids[3]) == nil)
        #expect(overlay.loadedRegister(for: ids[4]) == nil)
        #expect(overlay.loadedRegister(for: ids[5]) == nil)
    }

    @Test func commitAndQuickPasteFetchOffscreenRegistersOnDemandAndRespectMissingReferences() async throws {
        let ids = (0..<10).map { _ in UUID() }
        let summaries = ids.map(summary)
        var loaded: [UUID: LoadedRegister] = [:]
        for (index, id) in ids.enumerated() {
            loaded[id] = loadedRegister(id: id, text: "R\(index + 1)")
        }
        loaded[ids[8]] = loadedRegister(
            id: ids[8],
            text: "R9",
            missingReferences: [MissingFileReference(index: 0, displayName: "gone.txt")]
        )
        let loader = FakeRegisterLoader(
            active: summaries,
            loaded: loaded,
            healthResults: [ids[8]: false]
        )
        var committed: [UUID] = []
        let overlay = OverlayStore(loader: loader)
        overlay.onCommit = { committed.append($0.id) }
        overlay.markPresented()
        await overlay.waitForPendingSummaryLoad()
        overlay.selectNext()

        let blocked = await overlay.quickPasteLazily(slot: 9)
        #expect(blocked == nil)
        #expect(committed.isEmpty)
        #expect(await loader.singleSnapshotRequests.contains(ids[8]))
        #expect(await loader.presentationBuilds == 0)

        let committedNinth = await overlay.quickPasteLazily(slot: 3)
        #expect(committedNinth?.id == ids[2])
        #expect(committed == [ids[2]])

        let selected = await overlay.commitSelectedLazily()
        #expect(selected?.id == ids[1])
        #expect(committed == [ids[2], ids[1]])
        #expect(overlay.loadedRegister(for: ids[2]) == nil)
        #expect(overlay.loadedRegister(for: ids[1]) == nil)

        let viaCard = await overlay.commitLazily(registerID: ids[0])
        #expect(viaCard?.id == ids[0])
        #expect(committed == [ids[2], ids[1], ids[0]])
        #expect(overlay.loadedRegister(for: ids[0]) == nil)
    }

    @Test func dismissingDuringOnDemandCommitLoadCancelsCommit() async throws {
        let id = UUID()
        var committed: [UUID] = []
        let gate = RegisterLoadGate()
        let loader = FakeRegisterLoader(
            active: [summary(id)],
            loaded: [id: loadedRegister(id: id, text: "A")],
            loadGates: [id: gate]
        )
        let overlay = OverlayStore(loader: loader)
        overlay.onCommit = { committed.append($0.id) }
        overlay.markPresented()
        await overlay.waitForPendingSummaryLoad()

        let commitTask = Task {
            await overlay.commitLazily(registerID: id)
        }
        await gate.waitUntilHeld()
        overlay.markDismissed()
        await gate.release()
        let result = await commitTask.value
        #expect(result == nil)
        #expect(committed.isEmpty)
    }

    @Test func dismissingDuringFileHealthCheckCancelsCommit() async throws {
        let id = UUID()
        var committed: [UUID] = []
        let healthGate = RegisterLoadGate()
        let loader = FakeRegisterLoader(
            active: [summary(id)],
            loaded: [id: loadedRegister(id: id, text: "A")],
            healthGates: [id: healthGate]
        )
        let overlay = OverlayStore(loader: loader)
        overlay.onCommit = { committed.append($0.id) }
        overlay.markPresented()
        await overlay.waitForPendingSummaryLoad()

        let commitTask = Task {
            await overlay.commitLazily(registerID: id)
        }
        await healthGate.waitUntilHeld()
        overlay.markDismissed()
        await healthGate.release()
        let result = await commitTask.value

        #expect(result == nil)
        #expect(committed.isEmpty)
    }

    @Test func selectionChangeDuringFileHealthCheckCancelsOldSelectedCommit() async throws {
        let (oldID, newID) = (UUID(), UUID())
        var committed: [UUID] = []
        let healthGate = RegisterLoadGate()
        let loader = FakeRegisterLoader(
            active: [summary(oldID), summary(newID)],
            loaded: [
                oldID: loadedRegister(id: oldID, text: "Old"),
                newID: loadedRegister(id: newID, text: "New"),
            ],
            healthGates: [oldID: healthGate]
        )
        let overlay = OverlayStore(loader: loader)
        overlay.onCommit = { committed.append($0.id) }
        overlay.markPresented()
        await overlay.waitForPendingSummaryLoad()

        let commitTask = Task {
            await overlay.commitSelectedLazily()
        }
        await healthGate.waitUntilHeld()
        overlay.selectNext()
        await healthGate.release()
        let result = await commitTask.value

        #expect(result == nil)
        #expect(committed.isEmpty)
        #expect(overlay.selectedRegisterID == newID)
    }

    @Test func newerSelectedCardAndQuickPasteActionsInvalidateOlderActions() async throws {
        let ids = (0..<3).map { _ in UUID() }
        let firstLoadGate = RegisterLoadGate()
        let secondLoadGate = RegisterLoadGate()
        var committed: [UUID] = []
        let loader = FakeRegisterLoader(
            active: ids.map(summary),
            loaded: Dictionary(uniqueKeysWithValues: ids.enumerated().map { index, id in
                (id, loadedRegister(id: id, text: "R\(index + 1)"))
            }),
            loadGates: [ids[0]: firstLoadGate, ids[1]: secondLoadGate]
        )
        let overlay = OverlayStore(loader: loader)
        overlay.onCommit = { committed.append($0.id) }
        overlay.markPresented()
        await overlay.waitForPendingSummaryLoad()

        let selectedTask = Task {
            await overlay.commitSelectedLazily()
        }
        await firstLoadGate.waitUntilHeld()
        let cardTask = Task {
            await overlay.commitLazily(registerID: ids[1])
        }
        await secondLoadGate.waitUntilHeld()
        let quickPasteResult = await overlay.quickPasteLazily(slot: 3)

        await firstLoadGate.release()
        let selectedResult = await selectedTask.value
        await secondLoadGate.release()
        let cardResult = await cardTask.value

        #expect(quickPasteResult?.id == ids[2])
        #expect(selectedResult == nil)
        #expect(cardResult == nil)
        #expect(committed == [ids[2]])
    }

    @Test func selectionChangeDuringLoadCancelsOldSelectedCommit() async throws {
        let (oldID, newID) = (UUID(), UUID())
        var committed: [UUID] = []
        let loadGate = RegisterLoadGate()
        let loader = FakeRegisterLoader(
            active: [summary(oldID), summary(newID)],
            loaded: [
                oldID: loadedRegister(id: oldID, text: "Old"),
                newID: loadedRegister(id: newID, text: "New"),
            ],
            loadGates: [oldID: loadGate]
        )
        let overlay = OverlayStore(loader: loader)
        overlay.onCommit = { committed.append($0.id) }
        overlay.markPresented()
        await overlay.waitForPendingSummaryLoad()

        let commitTask = Task {
            await overlay.commitSelectedLazily()
        }
        await loadGate.waitUntilHeld()
        overlay.selectNext()
        await loadGate.release()
        let result = await commitTask.value

        #expect(result == nil)
        #expect(committed.isEmpty)
        #expect(overlay.selectedRegisterID == newID)
    }

    @Test func targetHiddenDuringFileHealthCheckCancelsCommit() async throws {
        let id = UUID()
        var committed: [UUID] = []
        let healthGate = RegisterLoadGate()
        let loader = FakeRegisterLoader(
            active: [summary(id)],
            searchResults: ["empty": []],
            loaded: [id: loadedRegister(id: id, text: "A")],
            healthGates: [id: healthGate]
        )
        let overlay = OverlayStore(loader: loader)
        overlay.onCommit = { committed.append($0.id) }
        overlay.markPresented()
        await overlay.waitForPendingSummaryLoad()

        let commitTask = Task {
            await overlay.commitLazily(registerID: id)
        }
        await healthGate.waitUntilHeld()
        overlay.searchQuery = "empty"
        await overlay.waitForPendingSummaryLoad()
        await healthGate.release()
        let result = await commitTask.value

        #expect(result == nil)
        #expect(committed.isEmpty)
        #expect(overlay.visibleRegisterSummaries.isEmpty)
    }

    @Test func dismissingCommitCallbackPreventsStaleActionFromCommitting() async throws {
        let (staleID, latestID) = (UUID(), UUID())
        var committed: [UUID] = []
        let healthGate = RegisterLoadGate()
        let loader = FakeRegisterLoader(
            active: [summary(staleID), summary(latestID)],
            loaded: [
                staleID: loadedRegister(id: staleID, text: "Stale"),
                latestID: loadedRegister(id: latestID, text: "Latest"),
            ],
            healthGates: [staleID: healthGate]
        )
        let overlay = OverlayStore(loader: loader)
        overlay.onCommit = { [weak overlay] in
            committed.append($0.id)
            overlay?.markDismissed()
        }
        overlay.markPresented()
        await overlay.waitForPendingSummaryLoad()

        let staleTask = Task {
            await overlay.commitLazily(registerID: staleID)
        }
        await healthGate.waitUntilHeld()
        let latestResult = await overlay.quickPasteLazily(slot: 2)
        #expect(latestResult?.id == latestID)
        #expect(committed == [latestID])
        #expect(!overlay.isPresented)

        await healthGate.release()
        let staleResult = await staleTask.value
        #expect(staleResult == nil)
        #expect(committed == [latestID])
    }

    @Test func publicLazyActionsCommitThroughOwnedTasks() async throws {
        let ids = (0..<3).map { _ in UUID() }
        var committed: [UUID] = []
        let loader = FakeRegisterLoader(
            active: ids.map(summary),
            loaded: Dictionary(uniqueKeysWithValues: ids.enumerated().map { index, id in
                (id, loadedRegister(id: id, text: "R\(index + 1)"))
            })
        )
        let overlay = OverlayStore(loader: loader)
        overlay.onCommit = { committed.append($0.id) }
        overlay.markPresented()
        await overlay.waitForPendingSummaryLoad()

        overlay.quickPaste(slot: 2)
        await overlay.waitForPendingRegisterAction()
        #expect(committed == [ids[1]])

        overlay.commit(registerID: ids[2])
        await overlay.waitForPendingRegisterAction()
        #expect(committed == [ids[1], ids[2]])

        overlay.commitSelected()
        await overlay.waitForPendingRegisterAction()
        #expect(committed == [ids[1], ids[2], ids[0]])
    }

    @Test func viewportEvictionDismissesPreviewForUnloadedRegister() async throws {
        let ids = (0..<5).map { _ in UUID() }
        let summaries = ids.map(summary)
        var loaded: [UUID: LoadedRegister] = [:]
        for (index, id) in ids.enumerated() {
            loaded[id] = loadedRegister(id: id, text: "R\(index)")
        }
        let loader = FakeRegisterLoader(active: summaries, loaded: loaded)
        let overlay = OverlayStore(loader: loader)
        overlay.markPresented()
        await overlay.waitForPendingSummaryLoad()

        await overlay.setVisibleRange(0..<2)
        #expect(overlay.loadedRegister(for: ids[0]) != nil)
        overlay.togglePreview()
        #expect(overlay.isPreviewPresented)

        await overlay.setVisibleRange(2..<4)
        #expect(overlay.loadedRegister(for: ids[0]) == nil)
        #expect(!overlay.isPreviewPresented)
    }

    @Test func lazyReloadDismissesPreview() async throws {
        let (a, b) = (UUID(), UUID())
        var loaded: [UUID: LoadedRegister] = [:]
        loaded[a] = loadedRegister(id: a, text: "A")
        loaded[b] = loadedRegister(id: b, text: "B")
        let loader = FakeRegisterLoader(
            active: [summary(a), summary(b)],
            loaded: loaded
        )
        let overlay = OverlayStore(loader: loader)
        overlay.markPresented()
        await overlay.waitForPendingSummaryLoad()
        await overlay.setVisibleRange(0..<2)
        overlay.togglePreview()
        #expect(overlay.isPreviewPresented)

        overlay.reloadRegisters()
        await overlay.waitForPendingSummaryLoad()
        #expect(!overlay.isPreviewPresented)
    }

    @Test func searchSelectsFirstVisibleAndCollapseRestoresPriorSelection() async throws {
        let (a, b, c) = (UUID(), UUID(), UUID())
        let summaries = [summary(c), summary(b), summary(a)]
        let loader = FakeRegisterLoader(
            active: summaries,
            searchResults: ["beta": [summary(b)]]
        )
        let overlay = OverlayStore(loader: loader)
        overlay.markPresented()
        await overlay.waitForPendingSummaryLoad()
        #expect(overlay.selectedRegisterID == c)

        overlay.toggleSearch()
        let startScrollToken = overlay.scrollToStartToken
        overlay.searchQuery = "beta"
        await overlay.waitForPendingSummaryLoad()
        #expect(overlay.visibleRegisterSummaries.map(\.id) == [b])
        #expect(overlay.selectedRegisterID == b)
        #expect(overlay.scrollToStartToken > startScrollToken)
        #expect(await loader.summaryRequests.last?.query == "beta")

        let selectionScrollToken = overlay.scrollToSelectionToken
        overlay.collapseSearch()
        await overlay.waitForPendingSummaryLoad()
        #expect(overlay.visibleRegisterSummaries.map(\.id) == [c, b, a])
        #expect(overlay.selectedRegisterID == c)
        #expect(overlay.scrollToSelectionToken > selectionScrollToken)
    }

    @Test func unsearchedSummariesAppearWhileLegacyBackfillIsPausedAndSearchFiltersAfter()
        async throws
    {
        let store = try StorageFixtures.makeStore()
        try store.saveRegisterBin(.clipboardHistory(updatedAt: CaptureTestSupport.baseTime))
        var ids: [UUID] = []
        for index in 0..<5 {
            let id = UUID()
            ids.append(id)
            try SearchBackfillFixtures.insertLegacy(
                into: store,
                id: id,
                text: "Legacy Row \(index)",
                entryTime: CaptureTestSupport.baseTime.addingTimeInterval(Double(index))
            )
        }
        try store.context.save()
        let gate = BackfillGate()
        let batches = BackfillBatchRecorder()
        let loader = SwiftDataRegisterLoader(
            container: store.container,
            searchTextBackfillBatchSize: 2,
            searchTextBackfillObserver: { batch in
                batches.record(batch)
                if batch.index == 1 {
                    try await gate.pause()
                }
            }
        )
        let overlay = OverlayStore(store: store, loader: loader)

        overlay.markPresented()
        await overlay.waitForPendingSummaryLoad()
        await gate.waitUntilEntered()

        #expect(overlay.visibleRegisterSummaries.map(\.id) == Array(ids.reversed()))
        #expect(overlay.selectedRegisterID == ids.last)
        #expect(batches.batches.map(\.registerIDs.count) == [2])
        #expect(!(try SearchBackfillFixtures.hasCompletionMarker(in: store)))

        await gate.release()
        overlay.searchQuery = "legacy"
        await overlay.waitForPendingSummaryLoad()
        #expect(overlay.visibleRegisterSummaries.map(\.id) == Array(ids.reversed()))
        #expect(try SearchBackfillFixtures.hasCompletionMarker(in: store))
    }

    @Test func missingReferencesFollowViewportEvictionAndReloadKeepsSelection() async throws {
        let (a, b, c) = (UUID(), UUID(), UUID())
        let extraIDs = (0..<2).map { _ in UUID() }
        var loaded: [UUID: LoadedRegister] = [:]
        loaded[a] = loadedRegister(id: a, text: "A")
        loaded[b] = loadedRegister(
            id: b,
            text: "B",
            missingReferences: [MissingFileReference(index: 0, displayName: "lost.txt")]
        )
        loaded[c] = loadedRegister(id: c, text: "C")
        for (index, id) in extraIDs.enumerated() {
            loaded[id] = loadedRegister(id: id, text: "Extra \(index)")
        }
        let loader = FakeRegisterLoader(
            active: [summary(a), summary(b), summary(c)] + extraIDs.map(summary),
            loaded: loaded
        )
        let overlay = OverlayStore(loader: loader)
        overlay.markPresented()
        await overlay.waitForPendingSummaryLoad()
        #expect(overlay.missingReferences(for: b).isEmpty)

        await overlay.setVisibleRange(2..<3)
        #expect(overlay.preparedRegisterIndexRange == 1..<4)
        #expect(overlay.missingReferences(for: b).map(\.displayName) == ["lost.txt"])
        #expect(overlay.loadedRegister(for: a) == nil)

        overlay.selectNext()
        #expect(overlay.selectedRegisterID == b)
        await loader.replaceActive([summary(a), summary(c)])
        overlay.reloadRegisters()
        await overlay.waitForPendingSummaryLoad()
        #expect(overlay.activeRegisterSummaries.map(\.id) == [a, c])
        #expect(overlay.selectedRegisterID == a)
        #expect(overlay.loadedRegister(for: b) == nil)
        #expect(overlay.missingReferences(for: b).isEmpty)
    }

    @Test func visibleLoadedCommitUsesCachedSnapshotWithoutFetchingAndRechecksHealth() async throws {
        let ids = (0..<2).map { _ in UUID() }
        let cached = loadedRegister(id: ids[0], text: "Cached")
        let loader = FakeRegisterLoader(
            active: ids.map(summary),
            loaded: [
                ids[0]: cached,
                ids[1]: loadedRegister(id: ids[1], text: "Second"),
            ]
        )
        var committed: [RegisterSnapshot] = []
        let overlay = OverlayStore(loader: loader)
        overlay.onCommit = { committed.append($0) }
        overlay.markPresented()
        await overlay.waitForPendingSummaryLoad()
        await overlay.setVisibleRange(0..<2)

        #expect(await loader.batchRequests.count == 1)
        #expect(await loader.presentationBuilds == 2)

        await loader.updateLoaded(loadedRegister(id: ids[0], text: "Changed"))
        await loader.setHealth(false, for: ids[0])

        let blocked = await overlay.commitSelectedLazily()
        #expect(blocked == nil)
        #expect(committed.isEmpty)
        #expect(await loader.healthChecks == [ids[0]])
        #expect(await loader.singleSnapshotRequests.isEmpty)
        #expect(await loader.batchRequests.count == 1)
        #expect(await loader.presentationBuilds == 2)

        await loader.setHealth(true, for: ids[0])
        let submitted = await overlay.commitSelectedLazily()
        #expect(submitted == cached.snapshot)
        #expect(committed == [cached.snapshot])
        #expect(await loader.healthChecks == [ids[0], ids[0]])
        #expect(await loader.singleSnapshotRequests.isEmpty)
        #expect(await loader.batchRequests.count == 1)
        #expect(await loader.presentationBuilds == 2)
    }

    @Test func cachedCardAndQuickPasteCommitWithoutFetchingSnapshots() async throws {
        let ids = (0..<3).map { _ in UUID() }
        let second = loadedRegister(id: ids[1], text: "Second")
        let third = loadedRegister(id: ids[2], text: "Third")
        let loader = FakeRegisterLoader(
            active: ids.map(summary),
            loaded: [
                ids[0]: loadedRegister(id: ids[0], text: "First"),
                ids[1]: second,
                ids[2]: third,
            ]
        )
        var committed: [UUID] = []
        let overlay = OverlayStore(loader: loader)
        overlay.onCommit = { committed.append($0.id) }
        overlay.markPresented()
        await overlay.waitForPendingSummaryLoad()
        await overlay.setVisibleRange(0..<3)

        let card = await overlay.commitLazily(registerID: ids[1])
        let pasted = await overlay.quickPasteLazily(slot: 3)

        #expect(card == second.snapshot)
        #expect(pasted == third.snapshot)
        #expect(committed == [ids[1], ids[2]])
        #expect(await loader.healthChecks == [ids[1], ids[2]])
        #expect(await loader.singleSnapshotRequests.isEmpty)
        #expect(await loader.batchRequests.count == 1)
        #expect(await loader.presentationBuilds == 3)
    }

    @Test func cachedCommitRevalidatesFreshHealthInsteadOfPresentation() async throws {
        let ids = (0..<2).map { _ in UUID() }
        let staleMissing = loadedRegister(
            id: ids[0],
            text: "Presented missing",
            missingReferences: [MissingFileReference(index: 0, displayName: "gone.txt")]
        )
        let staleHealthy = loadedRegister(id: ids[1], text: "Presented healthy")
        let loader = FakeRegisterLoader(
            active: ids.map(summary),
            loaded: [
                ids[0]: staleMissing,
                ids[1]: staleHealthy,
            ],
            healthResults: [
                ids[0]: true,
                ids[1]: false,
            ]
        )
        var committed: [UUID] = []
        let overlay = OverlayStore(loader: loader)
        overlay.onCommit = { committed.append($0.id) }
        overlay.markPresented()
        await overlay.waitForPendingSummaryLoad()
        await overlay.setVisibleRange(0..<2)

        #expect(overlay.missingReferences(for: ids[0]).map(\.displayName) == ["gone.txt"])
        #expect(overlay.missingReferences(for: ids[1]).isEmpty)

        let first = await overlay.commitSelectedLazily()
        #expect(first?.id == ids[0])
        overlay.selectNext()
        let second = await overlay.commitSelectedLazily()
        #expect(second == nil)
        #expect(committed == [ids[0]])
        #expect(await loader.healthChecks == [ids[0], ids[1]])
        #expect(await loader.singleSnapshotRequests.isEmpty)
        #expect(await loader.presentationBuilds == 2)
    }

    @Test func offscreenActionsLoadCompleteSnapshotsWithoutPresentation() async throws {
        let ids = (0..<9).map { _ in UUID() }
        var loaded: [UUID: LoadedRegister] = [:]
        for (index, id) in ids.enumerated() {
            loaded[id] = loadedRegister(id: id, text: "R\(index + 1)")
        }
        let complex = try complexRegister(id: ids[8])
        loaded[ids[8]] = RegisterCardPresentationBuilder.make(
            register: complex,
            missingReferences: []
        )
        let loader = FakeRegisterLoader(active: ids.map(summary), loaded: loaded)
        var committed: [RegisterSnapshot] = []
        let overlay = OverlayStore(loader: loader)
        overlay.onCommit = { committed.append($0) }
        overlay.markPresented()
        await overlay.waitForPendingSummaryLoad()
        for _ in 0..<3 {
            overlay.selectNext()
        }

        let selected = await overlay.commitSelectedLazily()
        let card = await overlay.commitLazily(registerID: ids[6])
        let pasted = await overlay.quickPasteLazily(slot: 9)

        #expect(selected?.id == ids[3])
        #expect(card?.id == ids[6])
        #expect(pasted == complex)
        #expect(committed.map(\.id) == [ids[3], ids[6], ids[8]])
        #expect(await loader.singleSnapshotRequests == [ids[3], ids[6], ids[8]])
        #expect(await loader.healthChecks == [ids[3], ids[6], ids[8]])
        #expect(await loader.batchRequests.isEmpty)
        #expect(await loader.presentationBuilds == 0)
        #expect(overlay.loadedRegister(for: ids[3]) == nil)
        #expect(overlay.loadedRegister(for: ids[6]) == nil)
        #expect(overlay.loadedRegister(for: ids[8]) == nil)

        let full = try #require(await CommitPlanner.plan(for: complex))
        let plain = try #require(
            await CommitPlanner.plan(for: complex, plainTextOnly: true)
        )
        #expect(full.pasteboardSnapshot == complex.capturedSnapshot)
        #expect(full.pasteboardSnapshot.items.map(\.representations.count) == [2, 2])
        #expect(plain.pasteboardSnapshot == .plainText("first\nsecond"))
        #expect(complex.localPayload != nil)
        #expect(complex.localMetadataPayload != nil)
        #expect(!complex.isProjectionEligible)
    }

    @Test func dismissingDuringCachedHealthCheckCancelsCommit() async throws {
        let id = UUID()
        var committed: [UUID] = []
        let healthGate = RegisterLoadGate()
        let loader = FakeRegisterLoader(
            active: [summary(id)],
            loaded: [id: loadedRegister(id: id, text: "A")],
            healthGates: [id: healthGate]
        )
        let overlay = OverlayStore(loader: loader)
        overlay.onCommit = { committed.append($0.id) }
        overlay.markPresented()
        await overlay.waitForPendingSummaryLoad()
        await overlay.setVisibleRange(0..<1)

        let commitTask = Task {
            await overlay.commitSelectedLazily()
        }
        await healthGate.waitUntilHeld()
        overlay.markDismissed()
        await healthGate.release()
        let result = await commitTask.value

        #expect(result == nil)
        #expect(committed.isEmpty)
        #expect(await loader.singleSnapshotRequests.isEmpty)
        #expect(await loader.healthChecks == [id])
        #expect(await loader.presentationBuilds == 1)
    }

    @Test func newerCachedActionInvalidatesOlderCachedActionDuringHealthCheck() async throws {
        let ids = (0..<2).map { _ in UUID() }
        var committed: [UUID] = []
        let healthGate = RegisterLoadGate()
        let loader = FakeRegisterLoader(
            active: ids.map(summary),
            loaded: [
                ids[0]: loadedRegister(id: ids[0], text: "Old"),
                ids[1]: loadedRegister(id: ids[1], text: "New"),
            ],
            healthGates: [ids[0]: healthGate]
        )
        let overlay = OverlayStore(loader: loader)
        overlay.onCommit = { committed.append($0.id) }
        overlay.markPresented()
        await overlay.waitForPendingSummaryLoad()
        await overlay.setVisibleRange(0..<2)

        let selectedTask = Task {
            await overlay.commitSelectedLazily()
        }
        await healthGate.waitUntilHeld()
        let cardResult = await overlay.commitLazily(registerID: ids[1])
        await healthGate.release()
        let selectedResult = await selectedTask.value

        #expect(cardResult?.id == ids[1])
        #expect(selectedResult == nil)
        #expect(committed == [ids[1]])
        #expect(await loader.singleSnapshotRequests.isEmpty)
        #expect(await loader.healthChecks == [ids[0], ids[1]])
        #expect(await loader.presentationBuilds == 2)
    }

    @Test func selectionChangeDuringCachedHealthCheckCancelsOldSelectedCommit() async throws {
        let (oldID, newID) = (UUID(), UUID())
        var committed: [UUID] = []
        let healthGate = RegisterLoadGate()
        let loader = FakeRegisterLoader(
            active: [summary(oldID), summary(newID)],
            loaded: [
                oldID: loadedRegister(id: oldID, text: "Old"),
                newID: loadedRegister(id: newID, text: "New"),
            ],
            healthGates: [oldID: healthGate]
        )
        let overlay = OverlayStore(loader: loader)
        overlay.onCommit = { committed.append($0.id) }
        overlay.markPresented()
        await overlay.waitForPendingSummaryLoad()
        await overlay.setVisibleRange(0..<2)

        let commitTask = Task {
            await overlay.commitSelectedLazily()
        }
        await healthGate.waitUntilHeld()
        overlay.selectNext()
        await healthGate.release()
        let result = await commitTask.value

        #expect(result == nil)
        #expect(committed.isEmpty)
        #expect(overlay.selectedRegisterID == newID)
        #expect(await loader.singleSnapshotRequests.isEmpty)
        #expect(await loader.presentationBuilds == 2)
    }

    @Test func cachedTargetHiddenDuringHealthCheckCancelsCommit() async throws {
        let id = UUID()
        var committed: [UUID] = []
        let healthGate = RegisterLoadGate()
        let loader = FakeRegisterLoader(
            active: [summary(id)],
            searchResults: ["empty": []],
            loaded: [id: loadedRegister(id: id, text: "A")],
            healthGates: [id: healthGate]
        )
        let overlay = OverlayStore(loader: loader)
        overlay.onCommit = { committed.append($0.id) }
        overlay.markPresented()
        await overlay.waitForPendingSummaryLoad()
        await overlay.setVisibleRange(0..<1)

        let commitTask = Task {
            await overlay.commitLazily(registerID: id)
        }
        await healthGate.waitUntilHeld()
        overlay.searchQuery = "empty"
        await overlay.waitForPendingSummaryLoad()
        await healthGate.release()
        let result = await commitTask.value

        #expect(result == nil)
        #expect(committed.isEmpty)
        #expect(overlay.visibleRegisterSummaries.isEmpty)
        #expect(await loader.singleSnapshotRequests.isEmpty)
    }

    private func complexRegister(id: UUID) throws -> RegisterSnapshot {
        let snapshot = PasteboardSnapshot(items: [
            PasteboardItemSnapshot(representations: [
                PasteboardRepresentationSnapshot(
                    type: "com.example.opaque",
                    data: Data([1, 2, 3])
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
                    type: "com.example.extra",
                    data: Data([4, 5])
                ),
            ]),
        ])
        let metadata = LocalRegisterMetadata(storageMode: .reference, files: [])
        return RegisterSnapshot(
            id: id,
            registerBinID: RegisterBinIdentifiers.clipboardHistory,
            kind: .text,
            text: "first\nsecond",
            sourceAppBundleID: "com.example.app",
            sourceAppName: "Example",
            snapshotPayload: try JSONEncoder().encode(snapshot),
            localPayload: Data([9, 8, 7]),
            localMetadataPayload: try JSONEncoder().encode(metadata),
            isSyncEligible: false,
            captureTime: Date(timeIntervalSince1970: 100),
            entryTime: Date(timeIntervalSince1970: 100),
            updatedAt: Date(timeIntervalSince1970: 100)
        )
    }
}
