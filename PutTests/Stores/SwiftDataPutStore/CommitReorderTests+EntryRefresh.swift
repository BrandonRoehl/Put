import Foundation
import Testing

@testable import Put

extension CommitReorderTests {
	@Test func refreshEntryTimeMovesRegisterToFrontAndKeepsCaptureTime() throws
	{
		let store = try StorageFixtures.makeStore()
		try store.saveRegisterBin(.clipboardHistory(updatedAt: base))
		let oldest = try seed(
			store,
			boardID: RegisterBinIdentifiers.clipboardHistory,
			text: "Oldest",
			offset: 0
		)
		_ = try seed(
			store,
			boardID: RegisterBinIdentifiers.clipboardHistory,
			text: "Middle",
			offset: 1
		)
		let newest = try seed(
			store,
			boardID: RegisterBinIdentifiers.clipboardHistory,
			text: "Newest",
			offset: 2
		)
		let commitTime = base.addingTimeInterval(100)

		let refreshed = try #require(
			try store.refreshEntryTime(id: oldest.id, at: commitTime)
		)

		#expect(refreshed.id == oldest.id)
		#expect(
			refreshed.registerBinID == RegisterBinIdentifiers.clipboardHistory
		)
		#expect(refreshed.captureTime == oldest.captureTime)
		#expect(refreshed.entryTime == commitTime)
		#expect(refreshed.updatedAt == commitTime)
		#expect(
			try store.clipboardHistoryRegisters().map(\.text) == [
				"Oldest", "Newest", "Middle",
			]
		)
		#expect(
			try store.register(id: newest.id)?.entryTime == newest.entryTime
		)
	}

	@Test
	func refreshEntryTimeWorksOnCustomRegisterBinAndOrdersAheadOfFutureEntries()
		throws
	{
		let store = try StorageFixtures.makeStore()
		let board = try store.createRegisterBin(
			name: "Work",
			color: .blue,
			at: base
		)
		let first = try seed(store, boardID: board.id, text: "First", offset: 0)
		let second = try seed(
			store,
			boardID: board.id,
			text: "Second",
			offset: 1
		)
		let future = try seed(
			store,
			boardID: board.id,
			text: "Future",
			offset: 500
		)

		let refreshed = try #require(
			try store.refreshEntryTime(
				id: first.id,
				at: base.addingTimeInterval(100)
			)
		)

		#expect(
			refreshed.entryTime
				== future.entryTime!.addingTimeInterval(store.entryStep)
		)
		#expect(refreshed.captureTime == first.captureTime)
		#expect(
			try store.registers(onRegisterBin: board.id).map(\.id) == [
				first.id, future.id, second.id,
			]
		)
	}

	@Test func refreshEntryTimeMissingRegisterReturnsNil() throws {
		let store = try StorageFixtures.makeStore()
		#expect(try store.refreshEntryTime(id: UUID(), at: base) == nil)
	}

	@Test func refreshEntryTimeAdvancesUpdatedAtPastClockSkewedPreviousValue()
		throws
	{
		let store = try StorageFixtures.makeStore()
		try store.saveRegisterBin(.clipboardHistory(updatedAt: base))
		let future = base.addingTimeInterval(500)
		let register = RegisterSnapshot(
			id: UUID(),
			registerBinID: RegisterBinIdentifiers.clipboardHistory,
			kind: .text,
			text: "Skewed",
			isSyncEligible: true,
			captureTime: base,
			entryTime: base,
			updatedAt: future
		)
		try store.saveRegister(register)

		let refreshed = try #require(
			try store.refreshEntryTime(
				id: register.id,
				at: base.addingTimeInterval(100)
			)
		)

		#expect(
			refreshed.updatedAt == future.addingTimeInterval(store.entryStep)
		)
		#expect(refreshed.captureTime == register.captureTime)
	}

	@Test func moveRegistersAdvancesUpdatedAtPastClockSkewedPreviousValue()
		throws
	{
		let store = try StorageFixtures.makeStore()
		try store.saveRegisterBin(.clipboardHistory(updatedAt: base))
		let board = try store.createRegisterBin(
			name: "Work",
			color: .blue,
			at: base
		)
		let future = base.addingTimeInterval(500)
		let register = RegisterSnapshot(
			id: UUID(),
			registerBinID: RegisterBinIdentifiers.clipboardHistory,
			kind: .text,
			text: "Skewed",
			isSyncEligible: true,
			captureTime: base,
			entryTime: base,
			updatedAt: future
		)
		try store.saveRegister(register)

		let moved = try #require(
			try store.moveRegister(
				id: register.id,
				toRegisterBin: board.id,
				at: base.addingTimeInterval(100)
			)
		)

		#expect(moved.updatedAt == future.addingTimeInterval(store.entryStep))
	}
}
