import Foundation
import Testing

@testable import Put

extension SearchFiltersTests {
	@Test func defaultsToActiveRegisterBinAndResetsToIt() {
		let other = UUID()
		var filters = SearchFilters(activeRegisterBinID: historyID)
		#expect(filters.registerBinIDs == [historyID])
		#expect(filters.selectedRegisterBinCount == 1)
		#expect(filters.isDefault(activeRegisterBinID: historyID))
		#expect(!filters.isDefault(activeRegisterBinID: other))

		filters.setRegisterBin(other, selected: true)
		#expect(filters.registerBinIDs == [historyID, other])
		#expect(!filters.isDefault(activeRegisterBinID: historyID))

		filters.reset(activeRegisterBinID: historyID)
		#expect(filters.registerBinIDs == [historyID])
		#expect(filters.isDefault(activeRegisterBinID: historyID))
	}

	@Test func togglingAndExplicitSelectionNeverEmptyTheScope() {
		let first = UUID()
		let second = UUID()
		var filters = SearchFilters(activeRegisterBinID: historyID)

		filters.toggleRegisterBin(first)
		filters.toggleRegisterBin(second)
		#expect(filters.registerBinIDs == [historyID, first, second])

		filters.toggleRegisterBin(historyID)
		#expect(filters.registerBinIDs == [first, second])

		filters.toggleRegisterBin(second)
		#expect(filters.registerBinIDs == [first])

		filters.toggleRegisterBin(first)
		#expect(filters.registerBinIDs == [first])

		filters.setRegisterBin(first, selected: false)
		#expect(filters.registerBinIDs == [first])

		filters.setRegisterBin(second, selected: true)
		filters.setRegisterBin(first, selected: false)
		#expect(filters.registerBinIDs == [second])
	}

	@Test
	func normalizeRemovesInaccessibleRegisterBinsAndRestoresActiveFallback() {
		let other = UUID()
		let locked = UUID()
		var filters = SearchFilters(registerBinIDs: [other, locked])

		filters.normalize(
			accessibleRegisterBinIDs: [historyID, other],
			activeRegisterBinID: historyID
		)
		#expect(filters.registerBinIDs == [other])

		filters.normalize(
			accessibleRegisterBinIDs: [historyID],
			activeRegisterBinID: historyID
		)
		#expect(filters.registerBinIDs == [historyID])
	}

	@Test
	func multiRegisterBinOrderSortsByEntryThenRegisterBinOrderThenStableID() {
		let base = Date(timeIntervalSince1970: 1_000)
		let lowID = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
		let highID = UUID(uuidString: "00000000-0000-0000-0000-000000000002")!

		// Newer entry wins regardless of RegisterBin order.
		#expect(
			StorageSnapshotSorting.multiRegisterBinRegisterOrder(
				lhsEntry: base.addingTimeInterval(2),
				lhsRegisterBinIndex: 3,
				lhsID: highID,
				rhsEntry: base.addingTimeInterval(1),
				rhsRegisterBinIndex: 0,
				rhsID: lowID
			)
		)
		// Equal entry: earlier RegisterBin order wins regardless of UUID.
		#expect(
			StorageSnapshotSorting.multiRegisterBinRegisterOrder(
				lhsEntry: base,
				lhsRegisterBinIndex: 0,
				lhsID: highID,
				rhsEntry: base,
				rhsRegisterBinIndex: 1,
				rhsID: lowID
			)
		)
		#expect(
			!StorageSnapshotSorting.multiRegisterBinRegisterOrder(
				lhsEntry: base,
				lhsRegisterBinIndex: 1,
				lhsID: lowID,
				rhsEntry: base,
				rhsRegisterBinIndex: 0,
				rhsID: highID
			)
		)
		// Equal entry and RegisterBin: stable UUID ascending.
		#expect(
			StorageSnapshotSorting.multiRegisterBinRegisterOrder(
				lhsEntry: base,
				lhsRegisterBinIndex: 1,
				lhsID: lowID,
				rhsEntry: base,
				rhsRegisterBinIndex: 1,
				rhsID: highID
			)
		)
		// Missing entry times sort last, then by RegisterBin order and ID.
		#expect(
			StorageSnapshotSorting.multiRegisterBinRegisterOrder(
				lhsEntry: base,
				lhsRegisterBinIndex: 5,
				lhsID: highID,
				rhsEntry: nil,
				rhsRegisterBinIndex: 0,
				rhsID: lowID
			)
		)
		#expect(
			StorageSnapshotSorting.multiRegisterBinRegisterOrder(
				lhsEntry: nil,
				lhsRegisterBinIndex: 0,
				lhsID: lowID,
				rhsEntry: nil,
				rhsRegisterBinIndex: 0,
				rhsID: highID
			)
		)
	}
}
