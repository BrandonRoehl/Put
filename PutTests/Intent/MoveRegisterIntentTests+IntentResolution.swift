import Foundation
import Testing

@testable import Put

extension MoveRegisterIntentTests {
	@Test func moveIntentReturnsUpdatedEntityAndRunsSharedRefreshHooks() throws
	{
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
		let work = try store.createRegisterBin(
			name: "Work",
			color: .green,
			at: base
		)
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
		let work = try store.createRegisterBin(
			name: "Work",
			color: .blue,
			at: base
		)
		let locked = try store.createRegisterBin(
			name: "Locked",
			color: .red,
			at: base
		)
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
