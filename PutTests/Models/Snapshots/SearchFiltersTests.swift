import Foundation
import Testing

@testable import Put

struct SearchFiltersTests {
    private let historyID = PutboardIdentifiers.clipboardHistory

    @Test func defaultsToActivePutboardAndResetsToIt() {
        let other = UUID()
        var filters = SearchFilters(activePutboardID: historyID)
        #expect(filters.putboardIDs == [historyID])
        #expect(filters.selectedPutboardCount == 1)
        #expect(filters.isDefault(activePutboardID: historyID))
        #expect(!filters.isDefault(activePutboardID: other))

        filters.setPutboard(other, selected: true)
        #expect(filters.putboardIDs == [historyID, other])
        #expect(!filters.isDefault(activePutboardID: historyID))

        filters.reset(activePutboardID: historyID)
        #expect(filters.putboardIDs == [historyID])
        #expect(filters.isDefault(activePutboardID: historyID))
    }

    @Test func togglingAndExplicitSelectionNeverEmptyTheScope() {
        let first = UUID()
        let second = UUID()
        var filters = SearchFilters(activePutboardID: historyID)

        filters.togglePutboard(first)
        filters.togglePutboard(second)
        #expect(filters.putboardIDs == [historyID, first, second])

        filters.togglePutboard(historyID)
        #expect(filters.putboardIDs == [first, second])

        filters.togglePutboard(second)
        #expect(filters.putboardIDs == [first])

        filters.togglePutboard(first)
        #expect(filters.putboardIDs == [first])

        filters.setPutboard(first, selected: false)
        #expect(filters.putboardIDs == [first])

        filters.setPutboard(second, selected: true)
        filters.setPutboard(first, selected: false)
        #expect(filters.putboardIDs == [second])
    }

    @Test func normalizeRemovesInaccessiblePutboardsAndRestoresActiveFallback() {
        let other = UUID()
        let locked = UUID()
        var filters = SearchFilters(putboardIDs: [other, locked])

        filters.normalize(
            accessiblePutboardIDs: [historyID, other],
            activePutboardID: historyID
        )
        #expect(filters.putboardIDs == [other])

        filters.normalize(
            accessiblePutboardIDs: [historyID],
            activePutboardID: historyID
        )
        #expect(filters.putboardIDs == [historyID])
    }

    @Test func multiPutboardOrderSortsByEntryThenPutboardOrderThenStableID() {
        let base = Date(timeIntervalSince1970: 1_000)
        let lowID = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
        let highID = UUID(uuidString: "00000000-0000-0000-0000-000000000002")!

        // Newer entry wins regardless of Putboard order.
        #expect(
            StorageSnapshotSorting.multiPutboardRegisterOrder(
                lhsEntry: base.addingTimeInterval(2),
                lhsPutboardIndex: 3,
                lhsID: highID,
                rhsEntry: base.addingTimeInterval(1),
                rhsPutboardIndex: 0,
                rhsID: lowID
            )
        )
        // Equal entry: earlier Putboard order wins regardless of UUID.
        #expect(
            StorageSnapshotSorting.multiPutboardRegisterOrder(
                lhsEntry: base,
                lhsPutboardIndex: 0,
                lhsID: highID,
                rhsEntry: base,
                rhsPutboardIndex: 1,
                rhsID: lowID
            )
        )
        #expect(
            !StorageSnapshotSorting.multiPutboardRegisterOrder(
                lhsEntry: base,
                lhsPutboardIndex: 1,
                lhsID: lowID,
                rhsEntry: base,
                rhsPutboardIndex: 0,
                rhsID: highID
            )
        )
        // Equal entry and Putboard: stable UUID ascending.
        #expect(
            StorageSnapshotSorting.multiPutboardRegisterOrder(
                lhsEntry: base,
                lhsPutboardIndex: 1,
                lhsID: lowID,
                rhsEntry: base,
                rhsPutboardIndex: 1,
                rhsID: highID
            )
        )
        // Missing entry times sort last, then by Putboard order and ID.
        #expect(
            StorageSnapshotSorting.multiPutboardRegisterOrder(
                lhsEntry: base,
                lhsPutboardIndex: 5,
                lhsID: highID,
                rhsEntry: nil,
                rhsPutboardIndex: 0,
                rhsID: lowID
            )
        )
        #expect(
            StorageSnapshotSorting.multiPutboardRegisterOrder(
                lhsEntry: nil,
                lhsPutboardIndex: 0,
                lhsID: lowID,
                rhsEntry: nil,
                rhsPutboardIndex: 0,
                rhsID: highID
            )
        )
    }

    @Test func pureSearchMatchingKeepsCaseDiacriticAndEmptyQueryRules() {
        let text = RegisterSnapshot(
            id: UUID(),
            putboardID: historyID,
            kind: .text,
            text: "Café Notes",
            sourceAppName: "Safari",
            isSyncEligible: true
        )
        #expect(text.matchesSearch(""))
        #expect(text.matchesSearch("CAFE"))
        #expect(text.matchesSearch("cafe\u{301}"))
        #expect(text.matchesSearch("notes"))
        #expect(text.matchesSearch("safari"))
        #expect(!text.matchesSearch("missing"))

        let image = RegisterSnapshot(
            id: UUID(),
            putboardID: historyID,
            kind: .image,
            text: nil,
            isSyncEligible: false
        )
        #expect(image.matchesSearch(""))
        #expect(!image.matchesSearch("anything"))
    }
}
