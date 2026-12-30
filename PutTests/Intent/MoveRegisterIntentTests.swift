import Foundation
import Testing

@testable import Put

private enum MoveIntentTestError: Error, Equatable {
    case saveFailed
}

struct MoveRegisterIntentTests {
    private let historyID = PutboardIdentifiers.clipboardHistory

    @Test func moveRegisterRefreshesEntryPreservesCaptureAndNotifiesOnce() throws {
        let store = try IntentFixtures.makeStore()
        let base = IntentFixtures.baseTime
        let work = try store.createPutboard(name: "Work", color: .blue, at: base)
        let registerID = UUID()
        let captured = base.addingTimeInterval(5)
        try IntentFixtures.saveRegister(
            in: store,
            id: registerID,
            on: historyID,
            kind: .text,
            text: "Move me",
            sourceAppName: "Notes",
            captureTime: captured,
            entryTime: base.addingTimeInterval(10),
            updatedAt: base.addingTimeInterval(10)
        )
        let service = PutIntentService(store: store)
        var refreshCount = 0
        service.onStoreMutated = { refreshCount += 1 }
        let moveTime = base.addingTimeInterval(100)

        let moved = try service.moveRegister(
            id: registerID,
            toPutboard: work.id,
            at: moveTime
        )

        #expect(moved.id == registerID)
        #expect(moved.putboardID == work.id)
        #expect(moved.text == "Move me")
        #expect(moved.kind == .text)
        #expect(moved.sourceAppName == "Notes")
        #expect(moved.entryTime == moveTime)
        #expect(moved.captureTime == captured)
        #expect(moved.updatedAt == moveTime)
        #expect(try store.register(id: registerID) == moved)
        #expect(try store.clipboardHistoryRegisters().isEmpty)
        #expect(try store.registers(onPutboard: work.id).map(\.id) == [registerID])
        #expect(refreshCount == 1)
    }

    @Test func moveRegisterToSamePutboardIsIdempotentSuccess() throws {
        let store = try IntentFixtures.makeStore()
        let base = IntentFixtures.baseTime
        let work = try store.createPutboard(name: "Work", color: .green, at: base)
        let registerID = UUID()
        let entered = base.addingTimeInterval(10)
        try IntentFixtures.saveRegister(
            in: store,
            id: registerID,
            on: work.id,
            text: "Already here",
            captureTime: base.addingTimeInterval(2),
            entryTime: entered,
            updatedAt: entered
        )
        let before = try #require(try store.register(id: registerID))
        let service = PutIntentService(store: store)
        var refreshCount = 0
        service.onStoreMutated = { refreshCount += 1 }

        let moved = try service.moveRegister(
            id: registerID,
            toPutboard: work.id,
            at: base.addingTimeInterval(100)
        )

        #expect(moved == before)
        #expect(try store.register(id: registerID) == before)
        #expect(try store.registers(onPutboard: work.id).map(\.id) == [registerID])
        #expect(refreshCount == 1)
    }

    @Test func moveRegisterRejectsMissingRegisterAndPutboardWithoutRefresh() throws {
        let store = try IntentFixtures.makeStore()
        let base = IntentFixtures.baseTime
        let registerID = UUID()
        try IntentFixtures.saveRegister(
            in: store,
            id: registerID,
            on: historyID,
            text: "Stay put",
            entryTime: base
        )
        let before = try #require(try store.register(id: registerID))
        let service = PutIntentService(store: store)
        var refreshCount = 0
        service.onStoreMutated = { refreshCount += 1 }

        let missingRegisterID = UUID()
        #expect(throws: PutIntentError.registerNotFound(missingRegisterID)) {
            try service.moveRegister(
                id: missingRegisterID,
                toPutboard: historyID,
                at: base.addingTimeInterval(10)
            )
        }
        let missingBoardID = UUID()
        #expect(throws: PutIntentError.putboardNotFound(missingBoardID)) {
            try service.moveRegister(
                id: registerID,
                toPutboard: missingBoardID,
                at: base.addingTimeInterval(10)
            )
        }

        #expect(try store.register(id: registerID) == before)
        #expect(refreshCount == 0)
    }

    @Test func moveRegisterRejectsLockedDestinationAndInaccessibleSource() throws {
        let store = try IntentFixtures.makeStore()
        let base = IntentFixtures.baseTime
        let access = FakePutboardAccess()
        let accessible = try store.createPutboard(name: "Work", color: .blue, at: base)
        let locked = try store.createPutboard(name: "Locked", color: .red, at: base)
        access.lockedBoardIDs.insert(locked.id)
        let registerID = UUID()
        try IntentFixtures.saveRegister(
            in: store,
            id: registerID,
            on: historyID,
            text: "Movable",
            entryTime: base
        )
        let lockedRegisterID = UUID()
        try IntentFixtures.saveRegister(
            in: store,
            id: lockedRegisterID,
            on: locked.id,
            text: "Secret",
            entryTime: base.addingTimeInterval(5)
        )
        let before = try #require(try store.register(id: registerID))
        let lockedBefore = try #require(try store.register(id: lockedRegisterID))
        let service = PutIntentService(store: store, access: access)
        var refreshCount = 0
        service.onStoreMutated = { refreshCount += 1 }

        #expect(throws: PutIntentError.putboardInaccessible(locked.id)) {
            try service.moveRegister(
                id: registerID,
                toPutboard: locked.id,
                at: base.addingTimeInterval(10)
            )
        }
        #expect(throws: PutIntentError.registerNotFound(lockedRegisterID)) {
            try service.moveRegister(
                id: lockedRegisterID,
                toPutboard: accessible.id,
                at: base.addingTimeInterval(10)
            )
        }

        #expect(try store.register(id: registerID) == before)
        #expect(try store.register(id: lockedRegisterID) == lockedBefore)
        #expect(refreshCount == 0)
    }

    @Test func moveRegisterIntoHistoryAppliesCapacityEviction() throws {
        let store = try IntentFixtures.makeStore()
        let base = IntentFixtures.baseTime
        let custom = try store.createPutboard(name: "Custom", color: .orange, at: base)
        try store.setHistoryCapacity(100)
        var historyIDs: [UUID] = []
        for index in 0..<100 {
            let id = UUID()
            historyIDs.append(id)
            try IntentFixtures.saveRegister(
                in: store,
                id: id,
                on: historyID,
                text: "History \(index)",
                entryTime: base.addingTimeInterval(Double(index))
            )
        }
        let movingID = UUID()
        let captured = base.addingTimeInterval(1)
        try IntentFixtures.saveRegister(
            in: store,
            id: movingID,
            on: custom.id,
            text: "Moving",
            captureTime: captured,
            entryTime: base.addingTimeInterval(50)
        )
        let service = PutIntentService(store: store)
        var refreshCount = 0
        service.onStoreMutated = { refreshCount += 1 }
        let moveTime = base.addingTimeInterval(500)

        let moved = try service.moveRegister(
            id: movingID,
            toPutboard: historyID,
            at: moveTime
        )

        #expect(moved.putboardID == historyID)
        #expect(moved.entryTime == moveTime)
        #expect(moved.captureTime == captured)
        let history = try store.clipboardHistoryRegisters()
        #expect(history.count == 100)
        #expect(history.first?.id == movingID)
        #expect(try store.register(id: historyIDs[0]) == nil)
        #expect(try store.register(id: historyIDs[1]) != nil)
        #expect(try store.registers(onPutboard: custom.id).isEmpty)
        #expect(refreshCount == 1)
    }

    @Test func moveRegisterSaveFailureReturnsStorageErrorWithoutRefresh() throws {
        let store = try IntentFixtures.makeStore()
        let base = IntentFixtures.baseTime
        let work = try store.createPutboard(name: "Work", color: .purple, at: base)
        let registerID = UUID()
        try IntentFixtures.saveRegister(
            in: store,
            id: registerID,
            on: historyID,
            text: "Unmovable",
            entryTime: base
        )
        let before = try #require(try store.register(id: registerID))
        let service = PutIntentService(store: store)
        var refreshCount = 0
        service.onStoreMutated = { refreshCount += 1 }
        store.injectedSaveFailure = MoveIntentTestError.saveFailed

        #expect(throws: PutIntentError.storageFailure) {
            try service.moveRegister(
                id: registerID,
                toPutboard: work.id,
                at: base.addingTimeInterval(100)
            )
        }

        #expect(try store.register(id: registerID) == before)
        #expect(refreshCount == 0)
    }

    @Test func moveIntentReturnsUpdatedEntityAndRunsSharedRefreshHooks() throws {
        let store = try IntentFixtures.makeStore()
        let base = IntentFixtures.baseTime
        let access = FakePutboardAccess()
        let moveTime = base.addingTimeInterval(250)
        let services = PutAppServices(
            store: store,
            access: access,
            now: { moveTime }
        )
        var reloadCount = 0
        var syncCount = 0
        services.configureRefreshHooks(
            reloadOverlay: { reloadCount += 1 },
            refreshSync: { syncCount += 1 },
            presentOverlay: {}
        )
        let work = try store.createPutboard(name: "Work", color: .green, at: base)
        let captured = base.addingTimeInterval(3)
        let registerID = UUID()
        try IntentFixtures.saveRegister(
            in: store,
            id: registerID,
            on: historyID,
            kind: .text,
            text: "Chained from Get Latest",
            sourceAppName: "Safari",
            captureTime: captured,
            entryTime: base.addingTimeInterval(10),
            updatedAt: base.addingTimeInterval(10)
        )
        let sourceBoard = try #require(try store.putboard(id: historyID))
        let destinationBoard = try #require(try store.putboard(id: work.id))
        let registerEntity = RegisterEntity(
            register: try #require(try store.register(id: registerID)),
            putboard: sourceBoard
        )
        let putboardEntity = PutboardEntity(snapshot: destinationBoard)

        let result = try MoveRegisterToPutboardIntent.resolve(
            register: registerEntity,
            putboard: putboardEntity,
            services: services
        )

        #expect(result.id == registerID)
        #expect(result.kind == .text)
        #expect(result.summary == "Chained from Get Latest")
        #expect(result.sourceAppName == "Safari")
        #expect(result.putboardName == "Work")
        #expect(result.captureTime == captured)
        #expect(result.entryTime == moveTime)
        #expect(try store.register(id: registerID)?.putboardID == work.id)
        #expect(reloadCount == 1)
        #expect(syncCount == 1)
        #expect(
            String(localized: MoveRegisterToPutboardIntent.title)
                == "Move Register to Putboard"
        )
    }

    @Test func moveIntentValidationAndSaveFailuresRunNoSuccessRefresh() throws {
        let store = try IntentFixtures.makeStore()
        let base = IntentFixtures.baseTime
        let access = FakePutboardAccess()
        let services = PutAppServices(
            store: store,
            access: access,
            now: { base.addingTimeInterval(100) }
        )
        var reloadCount = 0
        var syncCount = 0
        services.configureRefreshHooks(
            reloadOverlay: { reloadCount += 1 },
            refreshSync: { syncCount += 1 },
            presentOverlay: {}
        )
        let work = try store.createPutboard(name: "Work", color: .blue, at: base)
        let locked = try store.createPutboard(name: "Locked", color: .red, at: base)
        access.lockedBoardIDs.insert(locked.id)
        let registerID = UUID()
        try IntentFixtures.saveRegister(
            in: store,
            id: registerID,
            on: historyID,
            text: "Attempt",
            entryTime: base
        )
        let historyBoard = try #require(try store.putboard(id: historyID))
        let registerSnapshot = try #require(try store.register(id: registerID))
        let registerEntity = RegisterEntity(
            register: registerSnapshot,
            putboard: historyBoard
        )
        let lockedEntity = PutboardEntity(
            snapshot: try #require(try store.putboard(id: locked.id))
        )
        let workEntity = PutboardEntity(
            snapshot: try #require(try store.putboard(id: work.id))
        )

        #expect(throws: PutIntentError.putboardInaccessible(locked.id)) {
            try MoveRegisterToPutboardIntent.resolve(
                register: registerEntity,
                putboard: lockedEntity,
                services: services
            )
        }

        let missingBoardID = UUID()
        let missingBoardEntity = PutboardEntity(
            snapshot: PutboardSnapshot(
                id: missingBoardID,
                name: "Missing",
                colorName: PutboardPalette.gray.rawValue,
                orderIndex: 2
            )
        )
        #expect(throws: PutIntentError.putboardNotFound(missingBoardID)) {
            try MoveRegisterToPutboardIntent.resolve(
                register: registerEntity,
                putboard: missingBoardEntity,
                services: services
            )
        }

        let missingRegisterID = UUID()
        let missingRegisterEntity = RegisterEntity(
            register: RegisterSnapshot(
                id: missingRegisterID,
                putboardID: historyID,
                kind: .text,
                text: "Gone",
                entryTime: base
            ),
            putboard: historyBoard
        )
        #expect(throws: PutIntentError.registerNotFound(missingRegisterID)) {
            try MoveRegisterToPutboardIntent.resolve(
                register: missingRegisterEntity,
                putboard: workEntity,
                services: services
            )
        }

        store.injectedSaveFailure = MoveIntentTestError.saveFailed
        #expect(throws: PutIntentError.storageFailure) {
            try MoveRegisterToPutboardIntent.resolve(
                register: registerEntity,
                putboard: workEntity,
                services: services
            )
        }
        store.injectedSaveFailure = nil

        #expect(try store.register(id: registerID) == registerSnapshot)
        #expect(reloadCount == 0)
        #expect(syncCount == 0)
    }
}
