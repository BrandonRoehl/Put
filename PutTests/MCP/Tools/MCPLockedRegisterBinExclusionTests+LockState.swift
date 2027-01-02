import Foundation
import Testing

@testable import Put

extension MCPLockedRegisterBinExclusionTests {
	@Test
	func
		fakeLockStateExcludesLockedRegisterBinFromEveryMCPToolAndRestoresWhenUnlocked()
		async
		throws
	{
		let fixture = try makeFixture()
		let access = FakeRegisterBinAccess()
		access.lockedBoardIDs = [fixture.lockedBoard.id]
		let refreshCounter = RefreshCounter()
		let service = PutMCPToolService(
			store: fixture.store,
			access: access,
			now: { [base] in base.addingTimeInterval(100) },
			onStoreMutated: { refreshCounter.increment() }
		)

		try await assertLockedExclusion(service: service, fixture: fixture)

		// create_register_bin is unaffected and the new RegisterBin is unlocked.
		let created = try await service.callTool(
			name: "create_register_bin",
			arguments: [
				"name": .string("Created While Locked"),
				"color": .string("pink"),
			]
		)
		let createdID = try #require(
			created.objectValue?["id"]?.stringValue.flatMap(
				UUID.init(uuidString:)
			)
		)
		#expect(
			created.objectValue?["name"]?.stringValue == "Created While Locked"
		)
		#expect(created.objectValue?["color"]?.stringValue == "pink")
		#expect(refreshCounter.value == 1)
		#expect(
			try fixture.store.lockedRegisterBinIDs().contains(createdID)
				== false
		)
		let listAfterCreate = try await service.callTool(
			name: "list_register_bins",
			arguments: [:]
		)
		let boardIDs = try #require(
			listAfterCreate.objectValue?["registerBins"]?.arrayValue
		)
		.compactMap { $0.objectValue?["id"]?.stringValue }
		#expect(boardIDs.contains(createdID.uuidString))
		#expect(boardIDs.contains(fixture.lockedBoard.id.uuidString) == false)

		let unlockedCounter = RefreshCounter()
		let unlockedService = PutMCPToolService(
			store: fixture.store,
			access: access,
			now: { [base] in base.addingTimeInterval(100) },
			onStoreMutated: { unlockedCounter.increment() }
		)
		access.lockedBoardIDs = []
		try await assertUnlockedAccess(
			service: unlockedService,
			fixture: fixture,
			refreshCounter: unlockedCounter
		)
	}

	@Test
	func
		realLockStateExcludesLockedRegisterBinFromEveryMCPToolAndRestoresWhenUnlocked()
		async
		throws
	{
		let fixture = try makeFixture()
		try fixture.store.setLockedRegisterBinIDs([fixture.lockedBoard.id])
		let refreshCounter = RefreshCounter()
		let service = PutMCPToolService(
			store: fixture.store,
			access: LockedRegisterBinAccessProvider(),
			now: { [base] in base.addingTimeInterval(100) },
			onStoreMutated: { refreshCounter.increment() }
		)

		try await assertLockedExclusion(service: service, fixture: fixture)

		let created = try await service.callTool(
			name: "create_register_bin",
			arguments: ["name": .string("Also Created")]
		)
		#expect(created.objectValue?["color"]?.stringValue == "gray")
		#expect(refreshCounter.value == 1)
		#expect(
			try fixture.store.lockedRegisterBinIDs() == [fixture.lockedBoard.id]
		)

		let unlockedCounter = RefreshCounter()
		let unlockedService = PutMCPToolService(
			store: fixture.store,
			access: LockedRegisterBinAccessProvider(),
			now: { [base] in base.addingTimeInterval(100) },
			onStoreMutated: { unlockedCounter.increment() }
		)
		try fixture.store.setLockedRegisterBinIDs([])
		try await assertUnlockedAccess(
			service: unlockedService,
			fixture: fixture,
			refreshCounter: unlockedCounter
		)
	}
}
