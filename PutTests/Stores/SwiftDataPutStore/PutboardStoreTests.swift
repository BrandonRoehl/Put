import Carbon
import Foundation
import Testing

@testable import Put

struct PutboardStoreTests {
    private func makeStoreWithHistory() throws -> SwiftDataPutStore {
        let store = try StorageFixtures.makeStore()
        try store.savePutboard(
            .clipboardHistory(updatedAt: CaptureTestSupport.baseTime)
        )
        return store
    }

    private func saveText(
        _ text: String,
        on boardID: UUID,
        entry: Date,
        capture: Date? = nil,
        in store: SwiftDataPutStore
    ) throws -> RegisterSnapshot {
        let register = RegisterSnapshot(
            id: UUID(),
            putboardID: boardID,
            kind: .text,
            text: text,
            isSyncEligible: true,
            captureTime: capture ?? entry,
            entryTime: entry,
            updatedAt: entry
        )
        try store.saveRegister(register)
        return register
    }

    @Test func putboardCRUDPaletteNamesOrderAndClipboardHistoryImmutability() throws {
        let store = try makeStoreWithHistory()
        let base = CaptureTestSupport.baseTime
        let historyID = PutboardIdentifiers.clipboardHistory

        let work = try store.createPutboard(name: "  Work  ", color: .blue, at: base)
        #expect(work.name == "Work")
        #expect(work.colorName == PutboardPalette.blue.rawValue)
        #expect(work.orderIndex == 1)
        #expect(!work.isClipboardHistory)

        let blankNamed = try store.createPutboard(
            name: "   \n",
            color: .gray,
            at: base.addingTimeInterval(1)
        )
        #expect(blankNamed.name == "New Putboard")
        #expect(blankNamed.colorName == PutboardPalette.gray.rawValue)
        #expect(blankNamed.orderIndex == 2)

        let duplicate = try store.createPutboard(
            name: "Work",
            color: .red,
            at: base.addingTimeInterval(2)
        )
        #expect(duplicate.id != work.id)
        #expect(duplicate.name == "Work")
        #expect(duplicate.orderIndex == 3)
        #expect(
            try store.putboards().map(\.id) == [
                historyID, work.id, blankNamed.id, duplicate.id,
            ]
        )

        let renamed = try #require(
            try store.renamePutboard(id: work.id, to: "  Home  ", at: base)
        )
        #expect(renamed.name == "Home")
        let blankRename = try #require(
            try store.renamePutboard(id: work.id, to: "  \n ", at: base)
        )
        #expect(blankRename.name == "Home")

        let recolored = try #require(
            try store.recolorPutboard(id: work.id, color: .green, at: base)
        )
        #expect(recolored.colorName == PutboardPalette.green.rawValue)

        let historyRename = try #require(
            try store.renamePutboard(id: historyID, to: "Nope", at: base)
        )
        #expect(historyRename.name == "Clipboard History")
        let historyRecolor = try #require(
            try store.recolorPutboard(id: historyID, color: .pink, at: base)
        )
        #expect(historyRecolor.colorName == nil)
        try store.deleteCustomPutboard(id: historyID, at: base)
        #expect(try store.putboard(id: historyID) != nil)

        try store.reorderPutboards([duplicate.id, historyID, work.id], at: base)
        let reordered = try store.putboards()
        #expect(reordered.first?.id == historyID)
        #expect(
            reordered.filter(\.isCustom).map(\.id) == [
                duplicate.id, work.id, blankNamed.id,
            ])
        #expect(reordered.filter(\.isCustom).map(\.orderIndex) == [1, 2, 3])

        try store.deleteCustomPutboard(id: blankNamed.id, at: base)
        #expect(try store.putboard(id: blankNamed.id) == nil)
        #expect(
            try store.putboards().map(\.id) == [historyID, duplicate.id, work.id]
        )
        #expect(try store.putboards().filter(\.isCustom).map(\.orderIndex) == [1, 2])
    }

    @Test func capturesLandOnlyInClipboardHistoryAndCustomBoardsAreUnlimited() async throws {
        let harness = try CaptureHarness()
        let store = harness.store
        let base = CaptureTestSupport.baseTime
        let historyID = PutboardIdentifiers.clipboardHistory
        let custom = try store.createPutboard(name: "Keep", color: .purple, at: base)
        for index in 0..<3 {
            _ = try saveText(
                "manual \(index)",
                on: custom.id,
                entry: base.addingTimeInterval(Double(index)),
                in: store
            )
        }
        try store.setSetting("1", forKey: HistoryCapacity.settingKey)

        _ = await harness.copy("A", at: base.addingTimeInterval(10))
        _ = await harness.copy("B", at: base.addingTimeInterval(11))

        let history = try store.clipboardHistoryRegisters()
        #expect(history.map(\.text) == ["B"])
        #expect(history.allSatisfy { $0.putboardID == historyID })
        let customRegisters = try store.registers(onPutboard: custom.id)
        #expect(customRegisters.count == 3)
        #expect(customRegisters.allSatisfy { $0.putboardID == custom.id })
        let all = try store.registers()
        #expect(all.allSatisfy { $0.putboardID != nil })
        let boardIDs = Set(try store.putboards().map(\.id))
        #expect(
            all.allSatisfy { register in
                register.putboardID.map(boardIDs.contains) ?? false
            })
    }

    @Test func singleMoveReassignsOwnershipInsertsFrontAndPreservesCaptureTime() throws {
        let store = try makeStoreWithHistory()
        let base = CaptureTestSupport.baseTime
        let historyID = PutboardIdentifiers.clipboardHistory
        let custom = try store.createPutboard(name: "Custom", color: .orange, at: base)
        let first = try saveText("First", on: historyID, entry: base, in: store)
        let second = try saveText(
            "Second", on: historyID, entry: base.addingTimeInterval(1), in: store
        )
        let third = try saveText(
            "Third", on: historyID, entry: base.addingTimeInterval(2), in: store
        )
        _ = try saveText(
            "Existing", on: custom.id, entry: base.addingTimeInterval(3), in: store
        )
        let moveTime = base.addingTimeInterval(20)

        let moved = try #require(
            try store.moveRegister(id: second.id, toPutboard: custom.id, at: moveTime)
        )
        #expect(moved.putboardID == custom.id)
        #expect(moved.entryTime == moveTime)
        #expect(moved.captureTime == second.captureTime)
        #expect(moved.updatedAt == moveTime)
        #expect(try store.register(id: second.id)?.putboardID == custom.id)
        #expect(try store.clipboardHistoryRegisters().map(\.id) == [third.id, first.id])
        #expect(
            try store.registers(onPutboard: custom.id).map(\.text) == [
                "Second", "Existing",
            ]
        )

        let later = moveTime.addingTimeInterval(10)
        _ = try store.moveRegister(id: third.id, toPutboard: custom.id, at: later)
        #expect(
            try store.registers(onPutboard: custom.id).map(\.text) == [
                "Third", "Second", "Existing",
            ]
        )

        let backTime = later.addingTimeInterval(10)
        _ = try store.moveRegister(id: second.id, toPutboard: historyID, at: backTime)
        #expect(
            try store.registers(onPutboard: custom.id).map(\.text) == [
                "Third", "Existing",
            ])
        let history = try store.clipboardHistoryRegisters()
        #expect(history.map(\.id) == [second.id, first.id])
        #expect(history.first?.captureTime == second.captureTime)
        #expect(history.first?.entryTime == backTime)
    }

    @Test func batchMovePreservesInputOrderAtFrontAndRefreshesEntryTimes() throws {
        let store = try makeStoreWithHistory()
        let base = CaptureTestSupport.baseTime
        let historyID = PutboardIdentifiers.clipboardHistory
        let custom = try store.createPutboard(name: "Custom", color: .green, at: base)
        let a = try saveText("A", on: historyID, entry: base, in: store)
        let b = try saveText(
            "B", on: historyID, entry: base.addingTimeInterval(1), in: store
        )
        let c = try saveText(
            "C", on: historyID, entry: base.addingTimeInterval(2), in: store
        )
        let d = try saveText(
            "D", on: historyID, entry: base.addingTimeInterval(3), in: store
        )
        let existing = try saveText(
            "Existing",
            on: custom.id,
            entry: base.addingTimeInterval(4),
            in: store
        )
        let captures = Dictionary(
            uniqueKeysWithValues: [a, b, c, d, existing].map { ($0.id, $0.captureTime) }
        )
        let moveTime = base.addingTimeInterval(30)

        try store.moveRegisters(
            ids: [b.id, d.id, a.id],
            toPutboard: custom.id,
            at: moveTime, accessible: [historyID, custom.id]
        )
        let destination = try store.registers(onPutboard: custom.id)
        #expect(destination.map(\.id) == [b.id, d.id, a.id, existing.id])
        #expect(
            destination.allSatisfy { register in
                register.captureTime == (captures[register.id] ?? nil)
            })
        let movedEntries = destination.prefix(3).compactMap(\.entryTime)
        #expect(movedEntries[0] == moveTime)
        #expect(movedEntries[0] > movedEntries[1])
        #expect(movedEntries[1] > movedEntries[2])
        #expect(movedEntries[2] > existing.entryTime!)
        #expect(try store.clipboardHistoryRegisters().map(\.id) == [c.id])
        #expect(try store.registers().allSatisfy { $0.putboardID != nil })
    }

    @Test func batchMoveIgnoresRegistersAlreadyInDestinationAndRefreshesOnlyMoved() throws {
        let store = try makeStoreWithHistory()
        let base = CaptureTestSupport.baseTime
        let historyID = PutboardIdentifiers.clipboardHistory
        let custom = try store.createPutboard(name: "Custom", color: .orange, at: base)
        let existing = try saveText(
            "Existing",
            on: custom.id,
            entry: base.addingTimeInterval(5),
            in: store
        )
        let first = try saveText("First", on: historyID, entry: base, in: store)
        let second = try saveText(
            "Second", on: historyID, entry: base.addingTimeInterval(1), in: store
        )
        let moveTime = base.addingTimeInterval(30)

        let moved = try store.moveRegisters(
            ids: [existing.id, second.id, first.id],
            toPutboard: custom.id,
            at: moveTime, accessible: [historyID, custom.id]
        )

        #expect(moved == [second.id, first.id])
        let destination = try store.registers(onPutboard: custom.id)
        #expect(destination.map(\.id) == [second.id, first.id, existing.id])
        #expect(destination[2] == existing)
        #expect(destination[0].captureTime == second.captureTime)
        #expect(destination[1].captureTime == first.captureTime)
        #expect(destination[0].entryTime == moveTime)
        #expect(destination[1].entryTime! < destination[0].entryTime!)
        #expect(destination[1].entryTime! > existing.entryTime!)
        #expect(try store.clipboardHistoryRegisters().isEmpty)
    }

    @Test func batchMoveIntoHistoryAppliesCapacityEvictionToOldestEntered() throws {
        let store = try makeStoreWithHistory()
        let base = CaptureTestSupport.baseTime
        let historyID = PutboardIdentifiers.clipboardHistory
        let custom = try store.createPutboard(name: "Custom", color: .red, at: base)
        try store.setSetting("2", forKey: HistoryCapacity.settingKey)
        let oldHistory = try saveText(
            "Old History", on: historyID, entry: base, in: store
        )
        let newerHistory = try saveText(
            "Newer History", on: historyID, entry: base.addingTimeInterval(1), in: store
        )
        let first = try saveText(
            "First", on: custom.id, entry: base.addingTimeInterval(10), in: store
        )
        let second = try saveText(
            "Second", on: custom.id, entry: base.addingTimeInterval(11), in: store
        )
        let third = try saveText(
            "Third", on: custom.id, entry: base.addingTimeInterval(12), in: store
        )
        let moveTime = base.addingTimeInterval(100)

        let moved = try store.moveRegisters(
            ids: [first.id, second.id, third.id],
            toPutboard: historyID,
            at: moveTime, accessible: [historyID, custom.id]
        )

        #expect(moved == [first.id, second.id, third.id])
        #expect(try store.clipboardHistoryRegisters().map(\.id) == [first.id, second.id])
        #expect(try store.register(id: oldHistory.id) == nil)
        #expect(try store.register(id: newerHistory.id) == nil)
        #expect(try store.register(id: third.id) == nil)
        #expect(try store.registers(onPutboard: custom.id).isEmpty)
    }

    @Test func moveToHistoryEvictsOldestEnteredAndFailureIsPartialFree() throws {
        let store = try makeStoreWithHistory()
        let base = CaptureTestSupport.baseTime
        let historyID = PutboardIdentifiers.clipboardHistory
        let custom = try store.createPutboard(name: "Custom", color: .blue, at: base)
        try store.setSetting("1", forKey: HistoryCapacity.settingKey)
        let history = try saveText("History", on: historyID, entry: base, in: store)
        let moving = try saveText(
            "Moving", on: custom.id, entry: base.addingTimeInterval(1), in: store
        )
        let moveTime = base.addingTimeInterval(10)
        _ = try store.moveRegister(id: moving.id, toPutboard: historyID, at: moveTime)
        let historyAfter = try store.clipboardHistoryRegisters()
        #expect(historyAfter.map(\.id) == [moving.id])
        #expect(try store.register(id: history.id) == nil)
        #expect(historyAfter.first?.captureTime == moving.captureTime)
        #expect(historyAfter.first?.entryTime == moveTime)

        let valid = try saveText(
            "Valid", on: historyID, entry: base.addingTimeInterval(20), in: store
        )
        let missingID = UUID()
        let before = try #require(try store.register(id: valid.id))
        #expect(throws: PutStoreError.registerNotFound(missingID)) {
            try store.moveRegisters(
                ids: [valid.id, missingID],
                toPutboard: custom.id,
                at: base.addingTimeInterval(30), accessible: [historyID, custom.id]
            )
        }
        #expect(try store.register(id: valid.id) == before)
        let missingBoardID = UUID()
        #expect(throws: PutStoreError.putboardNotFound(missingBoardID)) {
            try store.moveRegister(
                id: valid.id,
                toPutboard: missingBoardID,
                at: base.addingTimeInterval(30)
            )
        }
        #expect(try store.register(id: valid.id) == before)
    }

    @Test func deletingCustomPutboardMovesRegistersBackAndEvictsOldestHistory() throws {
        let store = try makeStoreWithHistory()
        let base = CaptureTestSupport.baseTime
        let historyID = PutboardIdentifiers.clipboardHistory
        let custom = try store.createPutboard(name: "Custom", color: .pink, at: base)
        try store.setSetting("2", forKey: HistoryCapacity.settingKey)
        let old = try saveText("Old", on: historyID, entry: base, in: store)
        let newer = try saveText(
            "Newer", on: historyID, entry: base.addingTimeInterval(1), in: store
        )
        let keptNewest = try saveText(
            "Kept Newest",
            on: custom.id,
            entry: base.addingTimeInterval(10),
            capture: base.addingTimeInterval(0.5),
            in: store
        )
        let keptOlder = try saveText(
            "Kept Older",
            on: custom.id,
            entry: base.addingTimeInterval(5),
            capture: base.addingTimeInterval(0.25),
            in: store
        )
        let deleteTime = base.addingTimeInterval(50)

        try store.deleteCustomPutboard(id: custom.id, at: deleteTime)

        #expect(try store.putboard(id: custom.id) == nil)
        #expect(try store.putboards().map(\.id) == [historyID])
        let history = try store.clipboardHistoryRegisters()
        #expect(history.map(\.id) == [keptNewest.id, keptOlder.id])
        #expect(history[0].captureTime == keptNewest.captureTime)
        #expect(history[1].captureTime == keptOlder.captureTime)
        #expect(history[0].entryTime == deleteTime)
        #expect(history[1].entryTime! < history[0].entryTime!)
        #expect(history[1].entryTime! > newer.entryTime!)
        #expect(try store.register(id: old.id) == nil)
        #expect(try store.register(id: newer.id) == nil)
        #expect(try store.registers().count == 2)

        let emptyBoard = try store.createPutboard(name: "Empty", color: .gray, at: base)
        let countBefore = try store.registers().count
        try store.deleteCustomPutboard(id: emptyBoard.id, at: deleteTime)
        #expect(try store.putboard(id: emptyBoard.id) == nil)
        #expect(try store.registers().count == countBefore)
    }

    @Test func deletingRegisterWithMissingReferenceStillDeletesGlobally() async throws {
        let root = try FileTestFixtures.makeTempDirectory()
        let file = try FileTestFixtures.writeFile("missing.txt", in: root)
        let harness = try FileCaptureHarness(storageMode: .reference)
        let registerID = try #require(
            (await harness.copySnapshot(
                FileTestFixtures.snapshot(files: [file])
            ))?.registerID
        )
        try FileManager.default.removeItem(at: file)
        let register = try #require(try harness.store.register(id: registerID))
        #expect(harness.fileReferences.missingReferences(for: register).count == 1)

        try harness.store.deleteRegister(id: registerID)
        #expect(try harness.store.register(id: registerID) == nil)
        #expect(try harness.store.registers().isEmpty)
    }

    @Test func lastViewedPutboardAndHotKeyBindingsAreDeviceLocal() throws {
        let store = try makeStoreWithHistory()
        let base = CaptureTestSupport.baseTime
        let custom = try store.createPutboard(name: "Custom", color: .blue, at: base)
        #expect(try store.lastViewedPutboardID() == nil)

        let projectionBefore = try store.projectionSnapshot()
        try store.setLastViewedPutboardID(custom.id)
        #expect(try store.lastViewedPutboardID() == custom.id)
        #expect(try store.projectionSnapshot() == projectionBefore)

        let remoteBoard = PutboardSnapshot(
            id: UUID(),
            name: "Remote",
            colorName: PutboardPalette.red.rawValue,
            orderIndex: 2,
            updatedAt: base
        )
        try store.applyRemote(
            ProjectionSnapshot(
                putboards: [.clipboardHistory(), remoteBoard],
                registers: [],
                historyCapacity: 100,
                historyCapacityUpdatedAt: base
            )
        )
        #expect(try store.lastViewedPutboardID() == custom.id)
        #expect(try store.historyCapacity() == 100)

        #expect(HotKeyAction.activatePut.defaultBinding == .activatePutDefault)
        #expect(
            HotKeyAction.showNextPutboard.defaultBinding == .showNextPutboardDefault
        )
        #expect(
            HotKeyAction.showPreviousPutboard.defaultBinding
                == .showPreviousPutboardDefault
        )
        #expect(HotKeyBinding.showNextPutboardDefault.displayString == "⌘]")
        #expect(HotKeyBinding.showPreviousPutboardDefault.displayString == "⌘[")
        #expect(
            HotKeyBinding.showNextPutboardDefault.keyCode
                == UInt32(kVK_ANSI_RightBracket)
        )
        #expect(
            HotKeyBinding.showPreviousPutboardDefault.keyCode
                == UInt32(kVK_ANSI_LeftBracket)
        )

        #expect(try store.hotKeyBinding(for: .activatePut) == .activatePutDefault)
        #expect(
            try store.hotKeyBinding(for: .showNextPutboard)
                == .showNextPutboardDefault
        )
        let customBinding = HotKeyBinding(
            keyCode: UInt32(kVK_ANSI_N),
            modifiers: UInt32(cmdKey | optionKey)
        )
        try store.setHotKeyBinding(customBinding, for: .showNextPutboard)
        #expect(try store.hotKeyBinding(for: .showNextPutboard) == customBinding)
        #expect(
            try store.setting(forKey: HotKeyAction.showNextPutboard.settingKey)
                == customBinding.settingValue
        )
        try store.setHotKeyBinding(nil, for: .showNextPutboard)
        #expect(try store.hotKeyBinding(for: .showNextPutboard) == nil)
    }
}
