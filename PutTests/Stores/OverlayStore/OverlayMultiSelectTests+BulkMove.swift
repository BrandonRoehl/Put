import AppKit
import Carbon
import Foundation
import Testing

@testable import Put

extension OverlayMultiSelectTests {
	@Test
	func bulkMoveThroughOverlayMovesGroupPreservesOrderAndReconcilesSelection()
		async throws
	{
		let (store, ids) = try makeStore(texts: ["A", "B", "C", "D", "E"])
		let custom = try store.createRegisterBin(
			name: "Custom",
			color: .green,
			at: base.addingTimeInterval(10)
		)
		let existing = RegisterSnapshot(
			id: UUID(),
			registerBinID: custom.id,
			kind: .text,
			text: "Existing",
			isSyncEligible: true,
			captureTime: base.addingTimeInterval(11),
			entryTime: base.addingTimeInterval(11),
			updatedAt: base.addingTimeInterval(11)
		)
		try store.saveRegister(existing)
		let before = try store.registers()
		let captures = Dictionary(
			uniqueKeysWithValues: before.map { ($0.id, $0.captureTime) }
		)
		let overlay = makeOverlay(store: store)
		await overlay.presentForTesting()
		overlay.toggleSelection(registerID: ids[2])
		overlay.toggleSelection(registerID: ids[4])
		#expect(
			overlay.selectedRegisterIDsInVisibleOrder == [
				ids[0], ids[2], ids[4],
			]
		)
		let moveTime = base.addingTimeInterval(100)

		var reads: [Int] = []
		store.registerFetchObserver = { _, count in reads.append(count) }
		try overlay.moveSelectedRegisters(to: custom.id, at: moveTime)
		store.registerFetchObserver = nil
		#expect(reads == [3])
		await overlay.loadVisibleRegistersForTesting()

		let destination = try store.registers(onRegisterBin: custom.id)
		#expect(destination.map(\.id) == [ids[0], ids[2], ids[4], existing.id])
		for register in destination.prefix(3) {
			#expect(register.captureTime == captures[register.id]!)
			#expect(register.registerBinID == custom.id)
		}
		#expect(destination[0].entryTime == moveTime)
		#expect(destination[0].entryTime! > destination[1].entryTime!)
		#expect(destination[1].entryTime! > destination[2].entryTime!)
		#expect(destination[2].entryTime! > existing.entryTime!)
		#expect(
			try store.clipboardHistoryRegisters().map(\.id) == [ids[1], ids[3]]
		)
		#expect(overlay.visibleRegisters.map(\.id) == [ids[1], ids[3]])
		#expect(overlay.selectedRegisterIDs == [ids[1]])
		#expect(overlay.selectedRegisterID == ids[1])

		let missingDestination = UUID()
		#expect(
			throws: RegisterBinAccessError.inaccessibleRegisterBin(
				missingDestination
			)
		) {
			try overlay.moveSelectedRegisters(
				to: missingDestination,
				at: base.addingTimeInterval(200)
			)
		}
		#expect(
			try store.clipboardHistoryRegisters().map(\.id) == [ids[1], ids[3]]
		)
		#expect(overlay.selectedRegisterID == ids[1])
		#expect(overlay.selectedRegisterIDs == [ids[1]])
	}

	@Test func movingSelectionToCurrentRegisterBinIsNoOpAndPreservesSelection()
		async throws
	{
		let (store, ids) = try makeStore(texts: ["A", "B", "C"])
		let overlay = makeOverlay(store: store)
		await overlay.presentForTesting()
		overlay.extendSelection(to: ids[2])
		let before = try store.registers()

		try overlay.moveSelectedRegisters(
			to: historyID,
			at: base.addingTimeInterval(50)
		)

		#expect(try store.registers() == before)
		#expect(
			overlay.selectedRegisterIDsInVisibleOrder == [
				ids[0], ids[1], ids[2],
			]
		)
		#expect(overlay.selectedRegisterID == ids[2])
		#expect(overlay.visibleRegisters.map(\.id) == ids)
	}
}
