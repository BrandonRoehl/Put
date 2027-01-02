import Foundation
import Testing

@testable import Put

struct MCPLockedRegisterBinExclusionTests {
	let base = MCPTestSupport.base
	let historyID = RegisterBinIdentifiers.clipboardHistory

	final class RefreshCounter {
		private(set) var value = 0

		func increment() {
			value += 1
		}
	}

	struct Fixture {
		let store: SwiftDataPutStore
		let visibleBoard: RegisterBinSnapshot
		let lockedBoard: RegisterBinSnapshot
		let historyRegister: RegisterSnapshot
		let visibleRegister: RegisterSnapshot
		let lockedRegister: RegisterSnapshot
	}

	func makeFixture() throws -> Fixture {
		let store = try MCPTestSupport.makeStore()
		let visibleBoard = try MCPTestSupport.saveBoard(
			name: "Visible",
			color: .blue,
			order: 1,
			in: store
		)
		let lockedBoard = try MCPTestSupport.saveBoard(
			name: "Locked",
			color: .red,
			order: 2,
			in: store
		)
		let historyRegister = try MCPTestSupport.saveRegister(
			boardID: historyID,
			text: "Public history item",
			entryTime: base.addingTimeInterval(1),
			in: store
		)
		let visibleRegister = try MCPTestSupport.saveRegister(
			boardID: visibleBoard.id,
			text: "Public visible item",
			entryTime: base.addingTimeInterval(2),
			in: store
		)
		let lockedRegister = try MCPTestSupport.saveRegister(
			boardID: lockedBoard.id,
			text: "Confidential locked item",
			sourceBundleID: "com.example.Secret",
			sourceAppName: "SecretApp",
			entryTime: base.addingTimeInterval(3),
			in: store
		)
		return Fixture(
			store: store,
			visibleBoard: visibleBoard,
			lockedBoard: lockedBoard,
			historyRegister: historyRegister,
			visibleRegister: visibleRegister,
			lockedRegister: lockedRegister
		)
	}

	func assertJSONDoesNotContain(
		_ value: MCPJSONValue,
		_ secret: String
	) throws {
		let json = String(
			decoding: try MCPJSONCoding.encode(value),
			as: UTF8.self
		)
		#expect(!json.contains(secret))
	}

	@Test
	func lockAwareProviderExcludesLockedBoardsAndIgnoresStaleOrHistoryEntries()
		throws
	{
		let fixture = try makeFixture()
		let provider = LockedRegisterBinAccessProvider()
		try fixture.store.setLockedRegisterBinIDs([fixture.lockedBoard.id])

		let accessible = try provider.accessibleRegisterBins(in: fixture.store)
		#expect(
			accessible.map(\.id) == [
				historyID, fixture.visibleBoard.id,
			]
		)
		#expect(
			try provider.isRegisterBinAccessible(
				fixture.lockedBoard.id,
				in: fixture.store
			) == false
		)
		#expect(
			try provider.isRegisterBinAccessible(
				fixture.visibleBoard.id,
				in: fixture.store
			)
		)
		#expect(
			try provider.isRegisterBinAccessible(historyID, in: fixture.store)
		)
		#expect(
			try provider.isRegisterBinAccessible(UUID(), in: fixture.store)
				== false
		)

		// Stale IDs and Clipboard History cannot hide a board.
		try fixture.store.setLockedRegisterBinIDs([UUID(), historyID])
		let allBoards = try provider.accessibleRegisterBins(in: fixture.store)
		#expect(
			allBoards.map(\.id) == [
				historyID, fixture.visibleBoard.id, fixture.lockedBoard.id,
			]
		)
		#expect(
			try provider.isRegisterBinAccessible(historyID, in: fixture.store)
		)

		try fixture.store.setLockedRegisterBinIDs([])
		#expect(
			try provider.isRegisterBinAccessible(
				fixture.lockedBoard.id,
				in: fixture.store
			)
		)
	}
}
