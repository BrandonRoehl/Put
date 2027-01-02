import Foundation
import Testing

@testable import Put

extension MoveRegisterIntentTests {
	enum FailureScenario: String, CaseIterable, Sendable {
		case missingRegister
		case missingDestination
		case lockedDestination
		case storageFailure
	}

	@Test(arguments: FailureScenario.allCases)
	func moveIntentFailuresThrowTypedLocalizedErrors(
		_ scenario: FailureScenario
	) async throws {
		let store = try IntentFixtures.makeStore()
		let base = IntentFixtures.baseTime
		let access = FakeRegisterBinAccess()
		let services = PutAppServices(
			store: store,
			access: access,
			now: { base.addingTimeInterval(100) }
		)
		try services.prepare()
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
		let workEntity = RegisterBinEntity(
			snapshot: try #require(try store.registerBin(id: work.id))
		)
		let lockedEntity = RegisterBinEntity(
			snapshot: try #require(try store.registerBin(id: locked.id))
		)
		var reloadCount = 0
		services.configureRefreshHooks(
			reloadOverlay: { reloadCount += 1 },
			refreshSync: {},
			presentOverlay: {}
		)

		switch scenario {
		case .missingRegister:
			let missingID = UUID()
			let missingEntity = RegisterEntity(
				register: RegisterSnapshot(
					id: missingID,
					registerBinID: historyID,
					kind: .text,
					text: "Gone",
					entryTime: base
				),
				registerBin: historyBoard
			)
			await expectPutIntentError(.registerNotFound(missingID)) {
				try MoveRegisterToRegisterBinIntent.resolve(
					register: missingEntity,
					registerBin: workEntity,
					services: services
				)
			}
		case .missingDestination:
			let missingID = UUID()
			let missingEntity = RegisterBinEntity(
				snapshot: RegisterBinSnapshot(
					id: missingID,
					name: "Missing",
					colorName: RegisterBinPalette.gray.rawValue,
					orderIndex: 2
				)
			)
			await expectPutIntentError(.registerBinNotFound(missingID)) {
				try MoveRegisterToRegisterBinIntent.resolve(
					register: registerEntity,
					registerBin: missingEntity,
					services: services
				)
			}
		case .lockedDestination:
			await expectPutIntentError(.registerBinInaccessible(locked.id)) {
				try MoveRegisterToRegisterBinIntent.resolve(
					register: registerEntity,
					registerBin: lockedEntity,
					services: services
				)
			}
		case .storageFailure:
			store.injectedSaveFailure = MoveIntentTestError.saveFailed
			await expectPutIntentError(.storageFailure) {
				try MoveRegisterToRegisterBinIntent.resolve(
					register: registerEntity,
					registerBin: workEntity,
					services: services
				)
			}
		}

		#expect(try store.register(id: registerID) == registerSnapshot)
		#expect(reloadCount == 0)
	}
}
