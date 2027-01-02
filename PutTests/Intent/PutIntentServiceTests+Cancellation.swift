import Foundation
import Testing

@testable import Put

private struct ThrowingRegisterBinAccess: RegisterBinAccessProviding {
	let error: any Error

	func accessibleRegisterBins(in store: any PutStore) throws
		-> [RegisterBinSnapshot]
	{
		throw error
	}

	func isRegisterBinAccessible(_ id: UUID, in store: any PutStore) throws
		-> Bool
	{
		throw error
	}
}

extension PutIntentServiceTests {
	@Test func createFailuresPropagateCancellationBeforeStorageMapping()
		async
		throws
	{
		let store = try IntentFixtures.makeStore()
		let service = PutIntentService(store: store)
		var refreshCount = 0
		service.onStoreMutated = { refreshCount += 1 }

		store.injectedSaveFailure = CancellationError()
		await #expect(throws: CancellationError.self) {
			try service.createTextRegister(text: "cancelled")
		}
		store.injectedSaveFailure = CancellationError()
		await #expect(throws: CancellationError.self) {
			try service.createLinkRegister(urlString: "https://example.com")
		}
		#expect(refreshCount == 0)
		#expect(try store.registers().isEmpty)
	}

	@Test func moveFailurePropagatesCancellationBeforeStorageMapping()
		async
		throws
	{
		let store = try IntentFixtures.makeStore()
		let base = IntentFixtures.baseTime
		let work = try store.createRegisterBin(
			name: "Work",
			color: .blue,
			at: base
		)
		let registerID = UUID()
		try IntentFixtures.saveRegister(
			in: store,
			id: registerID,
			on: RegisterBinIdentifiers.clipboardHistory,
			text: "Stay",
			entryTime: base
		)
		let before = try #require(try store.register(id: registerID))
		let service = PutIntentService(store: store)
		var refreshCount = 0
		service.onStoreMutated = { refreshCount += 1 }
		store.injectedSaveFailure = CancellationError()

		await #expect(throws: CancellationError.self) {
			try service.moveRegister(
				id: registerID,
				toRegisterBin: work.id,
				at: base.addingTimeInterval(10)
			)
		}
		#expect(try store.register(id: registerID) == before)
		#expect(refreshCount == 0)
	}

	@Test func accessFailuresPropagateCancellationBeforeStorageMapping() throws
	{
		let store = try IntentFixtures.makeStore()
		let registerID = UUID()
		try IntentFixtures.saveRegister(
			in: store,
			id: registerID,
			on: RegisterBinIdentifiers.clipboardHistory,
			text: "Stay",
			entryTime: IntentFixtures.baseTime
		)
		let service = PutIntentService(
			store: store,
			access: ThrowingRegisterBinAccess(error: CancellationError())
		)

		#expect(throws: CancellationError.self) {
			try service.accessibleRegisterBins()
		}
		#expect(throws: CancellationError.self) {
			try service.accessibleRegisterBin(
				id: RegisterBinIdentifiers.clipboardHistory
			)
		}
		#expect(throws: CancellationError.self) {
			try service.accessibleRegister(id: registerID)
		}
	}
}
