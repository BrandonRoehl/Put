import Foundation
import Testing

@testable import Put

extension EntityQueryTests {
	@Test
	func gatedRelockDuringSummaryReadOmitsNewlyLockedRegister()
		async throws
	{
		let store = try IntentFixtures.makeStore()
		let privateBoard = try store.createRegisterBin(
			name: "Private",
			color: .red,
			at: IntentFixtures.baseTime
		)
		let privateID = UUID()
		let historyID = UUID()
		try IntentFixtures.saveRegister(
			in: store,
			id: privateID,
			on: privateBoard.id,
			text: "Secret",
			entryTime: IntentFixtures.baseTime.addingTimeInterval(2)
		)
		try IntentFixtures.saveRegister(
			in: store,
			id: historyID,
			on: RegisterBinIdentifiers.clipboardHistory,
			text: "Visible",
			entryTime: IntentFixtures.baseTime.addingTimeInterval(1)
		)
		let counting = CountingBatchPutStore(base: store)
		let query = RegisterEntityQuery(
			intentService: PutIntentService(
				store: counting,
				access: LockedRegisterBinAccessProvider()
			)
		)
		let gate = RegisterLoadGate()
		counting.gatedBatchCallIndex = 0
		counting.batchGate = gate

		let task = Task {
			try await query.entities(for: [privateID, historyID])
		}
		await gate.waitUntilHeld()
		try store.setLockedRegisterBinIDs([privateBoard.id])
		await gate.release()

		let entities = try await task.value
		#expect(entities.map(\.id) == [historyID])
		#expect(counting.batchRequests.count == 1)
	}

	@Test
	func gatedRelockDuringPayloadReadOmitsNewlyLockedRichRegister()
		async throws
	{
		let store = try IntentFixtures.makeStore()
		let privateBoard = try store.createRegisterBin(
			name: "Private",
			color: .red,
			at: IntentFixtures.baseTime
		)
		let richID = UUID()
		let historyID = UUID()
		try IntentFixtures.saveRegister(
			in: store,
			id: richID,
			on: privateBoard.id,
			kind: .richText,
			text: nil,
			snapshotPayload: try JSONEncoder().encode(
				PasteboardSnapshot.plainText("Secret rich")
			),
			entryTime: IntentFixtures.baseTime.addingTimeInterval(2)
		)
		try IntentFixtures.saveRegister(
			in: store,
			id: historyID,
			on: RegisterBinIdentifiers.clipboardHistory,
			text: "Visible",
			entryTime: IntentFixtures.baseTime.addingTimeInterval(1)
		)
		let counting = CountingBatchPutStore(base: store)
		let query = RegisterEntityQuery(
			intentService: PutIntentService(
				store: counting,
				access: LockedRegisterBinAccessProvider()
			)
		)
		let gate = RegisterLoadGate()
		counting.gatedBatchCallIndex = 1
		counting.batchGate = gate

		let task = Task {
			try await query.entities(for: [richID, historyID])
		}
		await gate.waitUntilHeld()
		try store.setLockedRegisterBinIDs([privateBoard.id])
		await gate.release()

		let entities = try await task.value
		#expect(entities.map(\.id) == [historyID])
		#expect(counting.batchRequests.count == 2)
		#expect(counting.batchRequests.last?.ids == [richID])
		#expect(counting.batchRequests.last?.includingSummaryPayloads == true)
	}
}

extension EntityQueryTests {
	@Test func movedAndDeletedSummaryRowsAreDroppedDuringFallback() async throws
	{
		let store = try IntentFixtures.makeStore()
		let locked = try store.createRegisterBin(
			name: "Locked",
			color: .red,
			at: IntentFixtures.baseTime
		)
		try store.setLockedRegisterBinIDs([locked.id])
		let moved = UUID()
		let deleted = UUID()
		let rich = UUID()
		let history = RegisterBinIdentifiers.clipboardHistory
		for id in [moved, deleted] {
			try IntentFixtures.saveRegister(
				in: store,
				id: id,
				on: history,
				text: "Previously visible",
				entryTime: IntentFixtures.baseTime
			)
		}
		try IntentFixtures.saveRegister(
			in: store,
			id: rich,
			on: history,
			kind: .richText,
			text: nil,
			snapshotPayload: try JSONEncoder().encode(
				PasteboardSnapshot.plainText("Fallback")
			),
			entryTime: IntentFixtures.baseTime
		)
		let counting = CountingBatchPutStore(base: store)
		let gate = RegisterLoadGate()
		counting.gatedBatchCallIndex = 1
		counting.batchGate = gate
		let query = RegisterEntityQuery(
			intentService: PutIntentService(store: counting)
		)
		let lookup = Task {
			try await query.entities(for: [moved, deleted, rich])
		}
		await gate.waitUntilHeld()
		let mutation = Result {
			_ = try store.moveRegister(
				id: moved,
				toRegisterBin: locked.id,
				at: IntentFixtures.baseTime
			)
			try store.deleteRegister(id: deleted)
		}
		await gate.release()
		let entities = try await lookup.value
		try mutation.get()
		#expect(entities.map(\.id) == [rich])
		#expect(entities.first?.summary == "Fallback")
	}
}
