import Foundation
import Testing

@testable import Put

private enum MoveIntentTestError: Error, Equatable {
    case saveFailed
}

struct MoveRegisterIntentTests {
    private let historyID = RegisterBinIdentifiers.clipboardHistory

    @Test func moveRegisterRefreshesEntryPreservesCaptureAndNotifiesOnce() throws {
        let store = try IntentFixtures.makeStore()
        let base = IntentFixtures.baseTime
        let work = try store.createRegisterBin(name: "Work", color: .blue, at: base)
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
            toRegisterBin: work.id,
            at: moveTime
        )

        #expect(moved.id == registerID)
        #expect(moved.registerBinID == work.id)
        #expect(moved.text == "Move me")
        #expect(moved.kind == .text)
        #expect(moved.sourceAppName == "Notes")
        #expect(moved.entryTime == moveTime)
        #expect(moved.captureTime == captured)
        #expect(moved.updatedAt == moveTime)
        #expect(try store.register(id: registerID) == moved)
        #expect(try store.clipboardHistoryRegisters().isEmpty)
        #expect(try store.registers(onRegisterBin: work.id).map(\.id) == [registerID])
        #expect(refreshCount == 1)
    }

    @Test func moveRegisterToSameRegisterBinIsIdempotentSuccess() throws {
        let store = try IntentFixtures.makeStore()
        let base = IntentFixtures.baseTime
        let work = try store.createRegisterBin(name: "Work", color: .green, at: base)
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
            toRegisterBin: work.id,
            at: base.addingTimeInterval(100)
        )

        #expect(moved == before)
        #expect(try store.register(id: registerID) == before)
        #expect(try store.registers(onRegisterBin: work.id).map(\.id) == [registerID])
        #expect(refreshCount == 1)
    }

    @Test func moveRegisterRejectsMissingRegisterAndRegisterBinWithoutRefresh() throws {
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
                toRegisterBin: historyID,
                at: base.addingTimeInterval(10)
            )
        }
        let missingBoardID = UUID()
        #expect(throws: PutIntentError.registerBinNotFound(missingBoardID)) {
            try service.moveRegister(
                id: registerID,
                toRegisterBin: missingBoardID,
                at: base.addingTimeInterval(10)
            )
        }

        #expect(try store.register(id: registerID) == before)
        #expect(refreshCount == 0)
    }

    @Test func moveRegisterRejectsLockedDestinationAndInaccessibleSource() throws {
        let store = try IntentFixtures.makeStore()
        let base = IntentFixtures.baseTime
        let access = FakeRegisterBinAccess()
        let accessible = try store.createRegisterBin(name: "Work", color: .blue, at: base)
        let locked = try store.createRegisterBin(name: "Locked", color: .red, at: base)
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

        #expect(throws: PutIntentError.registerBinInaccessible(locked.id)) {
            try service.moveRegister(
                id: registerID,
                toRegisterBin: locked.id,
                at: base.addingTimeInterval(10)
            )
        }
        #expect(throws: PutIntentError.registerNotFound(lockedRegisterID)) {
            try service.moveRegister(
                id: lockedRegisterID,
                toRegisterBin: accessible.id,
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
        let custom = try store.createRegisterBin(name: "Custom", color: .orange, at: base)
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
            toRegisterBin: historyID,
            at: moveTime
        )

        #expect(moved.registerBinID == historyID)
        #expect(moved.entryTime == moveTime)
        #expect(moved.captureTime == captured)
        let history = try store.clipboardHistoryRegisters()
        #expect(history.count == 100)
        #expect(history.first?.id == movingID)
        #expect(try store.register(id: historyIDs[0]) == nil)
        #expect(try store.register(id: historyIDs[1]) != nil)
        #expect(try store.registers(onRegisterBin: custom.id).isEmpty)
        #expect(refreshCount == 1)
    }

    @Test func moveRegisterSaveFailureReturnsStorageErrorWithoutRefresh() throws {
        let store = try IntentFixtures.makeStore()
        let base = IntentFixtures.baseTime
        let work = try store.createRegisterBin(name: "Work", color: .purple, at: base)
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
                toRegisterBin: work.id,
                at: base.addingTimeInterval(100)
            )
        }

        #expect(try store.register(id: registerID) == before)
        #expect(refreshCount == 0)
    }

    @Test func moveIntentReturnsUpdatedEntityAndRunsSharedRefreshHooks() throws {
        let store = try IntentFixtures.makeStore()
        let base = IntentFixtures.baseTime
        let access = FakeRegisterBinAccess()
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
        let work = try store.createRegisterBin(name: "Work", color: .green, at: base)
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
        let sourceBoard = try #require(try store.registerBin(id: historyID))
        let destinationBoard = try #require(try store.registerBin(id: work.id))
        let registerEntity = RegisterEntity(
            register: try #require(try store.register(id: registerID)),
            registerBin: sourceBoard
        )
        let registerBinEntity = RegisterBinEntity(snapshot: destinationBoard)

        let result = try MoveRegisterToRegisterBinIntent.resolve(
            register: registerEntity,
            registerBin: registerBinEntity,
            services: services
        )

        #expect(result.id == registerID)
        #expect(result.kind == .text)
        #expect(result.summary == "Chained from Get Latest")
        #expect(result.sourceAppName == "Safari")
        #expect(result.registerBinName == "Work")
        #expect(result.captureTime == captured)
        #expect(result.entryTime == moveTime)
        #expect(try store.register(id: registerID)?.registerBinID == work.id)
        #expect(reloadCount == 1)
        #expect(syncCount == 1)
        #expect(
            String(localized: MoveRegisterToRegisterBinIntent.title)
                == "Move Register to Bin"
        )
    }

    @Test func moveIntentValidationAndSaveFailuresRunNoSuccessRefresh() throws {
        let store = try IntentFixtures.makeStore()
        let base = IntentFixtures.baseTime
        let access = FakeRegisterBinAccess()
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
        let work = try store.createRegisterBin(name: "Work", color: .blue, at: base)
        let locked = try store.createRegisterBin(name: "Locked", color: .red, at: base)
        access.lockedBoardIDs.insert(locked.id)
        let registerID = UUID()
        try IntentFixtures.saveRegister(
            in: store,
            id: registerID,
            on: historyID,
            text: "Attempt",
            entryTime: base
        )
        let historyBoard = try #require(try store.registerBin(id: historyID))
        let registerSnapshot = try #require(try store.register(id: registerID))
        let registerEntity = RegisterEntity(
            register: registerSnapshot,
            registerBin: historyBoard
        )
        let lockedEntity = RegisterBinEntity(
            snapshot: try #require(try store.registerBin(id: locked.id))
        )
        let workEntity = RegisterBinEntity(
            snapshot: try #require(try store.registerBin(id: work.id))
        )

        #expect(throws: PutIntentError.registerBinInaccessible(locked.id)) {
            try MoveRegisterToRegisterBinIntent.resolve(
                register: registerEntity,
                registerBin: lockedEntity,
                services: services
            )
        }

        let missingBoardID = UUID()
        let missingBoardEntity = RegisterBinEntity(
            snapshot: RegisterBinSnapshot(
                id: missingBoardID,
                name: "Missing",
                colorName: RegisterBinPalette.gray.rawValue,
                orderIndex: 2
            )
        )
        #expect(throws: PutIntentError.registerBinNotFound(missingBoardID)) {
            try MoveRegisterToRegisterBinIntent.resolve(
                register: registerEntity,
                registerBin: missingBoardEntity,
                services: services
            )
        }

        let missingRegisterID = UUID()
        let missingRegisterEntity = RegisterEntity(
            register: RegisterSnapshot(
                id: missingRegisterID,
                registerBinID: historyID,
                kind: .text,
                text: "Gone",
                entryTime: base
            ),
            registerBin: historyBoard
        )
        #expect(throws: PutIntentError.registerNotFound(missingRegisterID)) {
            try MoveRegisterToRegisterBinIntent.resolve(
                register: missingRegisterEntity,
                registerBin: workEntity,
                services: services
            )
        }

        store.injectedSaveFailure = MoveIntentTestError.saveFailed
        #expect(throws: PutIntentError.storageFailure) {
            try MoveRegisterToRegisterBinIntent.resolve(
                register: registerEntity,
                registerBin: workEntity,
                services: services
            )
        }
        store.injectedSaveFailure = nil

        #expect(try store.register(id: registerID) == registerSnapshot)
        #expect(reloadCount == 0)
        #expect(syncCount == 0)
    }
}
