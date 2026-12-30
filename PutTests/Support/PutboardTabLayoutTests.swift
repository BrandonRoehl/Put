import CoreGraphics
import Foundation
import Testing

@testable import Put

struct PutboardTabLayoutTests {
    private func board(
        _ name: String,
        id: UUID = UUID()
    ) -> PutboardSnapshot {
        PutboardSnapshot(id: id, name: name)
    }

    private func fixedMeasure(_ width: CGFloat) -> (String, CGFloat) -> CGFloat {
        { _, _ in width }
    }

    @Test func fitThresholdIncludesExactWidthAndRejectsOnePointLess() {
        let boards = [board("One")]
        let tabWidth = PutboardTabLayout.tabWidth(
            name: "One",
            isEditing: false,
            scale: 1,
            measureText: fixedMeasure(10)
        )
        let leadingWidth: CGFloat = 28
        let chrome =
            leadingWidth + PutboardTabLayout.outerSpacing * 2
            + PutboardTabLayout.plusWidth
        let exactWidth = chrome + tabWidth

        #expect(
            PutboardTabLayout.fits(
                putboards: boards,
                editingPutboardID: nil,
                leadingWidth: leadingWidth,
                availableWidth: exactWidth,
                scale: 1,
                measureText: fixedMeasure(10)
            )
        )
        #expect(
            !PutboardTabLayout.fits(
                putboards: boards,
                editingPutboardID: nil,
                leadingWidth: leadingWidth,
                availableWidth: exactWidth - 0.5,
                scale: 1,
                measureText: fixedMeasure(10)
            )
        )
    }

    @Test func fitIncludesTabSpacingBetweenEachTab() {
        let boards = [board("A"), board("B"), board("C")]
        let tabWidth = PutboardTabLayout.tabWidth(
            name: "A",
            isEditing: false,
            scale: 1,
            measureText: fixedMeasure(10)
        )
        let leadingWidth: CGFloat = 28
        let chrome =
            leadingWidth + PutboardTabLayout.outerSpacing * 2
            + PutboardTabLayout.plusWidth
        let exactWidth =
            chrome + tabWidth * 3 + PutboardTabLayout.tabSpacing * 2

        #expect(
            PutboardTabLayout.fits(
                putboards: boards,
                editingPutboardID: nil,
                leadingWidth: leadingWidth,
                availableWidth: exactWidth,
                scale: 1,
                measureText: fixedMeasure(10)
            )
        )
        #expect(
            !PutboardTabLayout.fits(
                putboards: boards,
                editingPutboardID: nil,
                leadingWidth: leadingWidth,
                availableWidth: exactWidth - 0.5,
                scale: 1,
                measureText: fixedMeasure(10)
            )
        )
    }

    @Test func largeNamesAndScaleWidenTabsAndTriggerOverflow() {
        let measure: (String, CGFloat) -> CGFloat = { name, scale in
            CGFloat(name.count) * 10 * scale
        }
        let shortWidth = PutboardTabLayout.tabWidth(
            name: "A",
            isEditing: false,
            scale: 1,
            measureText: measure
        )
        let longWidth = PutboardTabLayout.tabWidth(
            name: "A much longer Putboard name",
            isEditing: false,
            scale: 1,
            measureText: measure
        )
        let scaledWidth = PutboardTabLayout.tabWidth(
            name: "A much longer Putboard name",
            isEditing: false,
            scale: 2,
            measureText: measure
        )
        #expect(longWidth > shortWidth)
        #expect(scaledWidth > longWidth)

        let shortBoard = [board("A")]
        let longBoard = [board("A much longer Putboard name")]
        let availableWidth = shortWidth + 120
        #expect(
            PutboardTabLayout.fits(
                putboards: shortBoard,
                editingPutboardID: nil,
                leadingWidth: 28,
                availableWidth: availableWidth,
                scale: 1,
                measureText: measure
            )
        )
        #expect(
            !PutboardTabLayout.fits(
                putboards: longBoard,
                editingPutboardID: nil,
                leadingWidth: 28,
                availableWidth: availableWidth,
                scale: 1,
                measureText: measure
            )
        )
        #expect(
            PutboardTabLayout.fits(
                putboards: longBoard,
                editingPutboardID: nil,
                leadingWidth: 28,
                availableWidth: longWidth + 120,
                scale: 1,
                measureText: measure
            )
        )
        #expect(
            !PutboardTabLayout.fits(
                putboards: longBoard,
                editingPutboardID: nil,
                leadingWidth: 28,
                availableWidth: longWidth + 120,
                scale: 2,
                measureText: measure
            )
        )
    }

    @Test func measuredTextWidthsGrowWithContentAndScale() {
        let short = PutboardTabLayout.tabWidth(name: "A", isEditing: false)
        let long = PutboardTabLayout.tabWidth(
            name: "A very long Putboard name with wide characters",
            isEditing: false
        )
        let scaled = PutboardTabLayout.tabWidth(
            name: "A very long Putboard name with wide characters",
            isEditing: false,
            scale: 2
        )
        #expect(long > short)
        #expect(scaled > long)
        #expect(scaled.isFinite)
    }

    @Test func editingTabUsesFixedAccessoryWidth() {
        let normalWidth = PutboardTabLayout.tabWidth(
            name: "New Putboard",
            isEditing: false,
            scale: 1,
            measureText: fixedMeasure(10)
        )
        let editingWidth = PutboardTabLayout.tabWidth(
            name: "New Putboard",
            isEditing: true,
            scale: 1,
            measureText: fixedMeasure(10)
        )
        let longEditingWidth = PutboardTabLayout.tabWidth(
            name: "A much longer name that should not widen the field",
            isEditing: true,
            scale: 1,
            measureText: fixedMeasure(200)
        )
        #expect(editingWidth == longEditingWidth)
        #expect(editingWidth > normalWidth)
        #expect(editingWidth == PutboardTabLayout.editingAccessoryWidth)

        let editingBoard = board("New Putboard")
        let fitsNormal = PutboardTabLayout.fits(
            putboards: [editingBoard],
            editingPutboardID: nil,
            leadingWidth: 28,
            availableWidth: normalWidth + 120,
            scale: 1,
            measureText: fixedMeasure(10)
        )
        let fitsEditing = PutboardTabLayout.fits(
            putboards: [editingBoard],
            editingPutboardID: editingBoard.id,
            leadingWidth: 28,
            availableWidth: normalWidth + 120,
            scale: 1,
            measureText: fixedMeasure(10)
        )
        #expect(fitsNormal)
        #expect(!fitsEditing)
    }

    @Test func fitDetectionStopsMeasuringOnceOverflowIsKnown() {
        let boards = (0..<1_000).map { board("Board \($0)") }
        var measuredCount = 0
        let measure: (String, CGFloat) -> CGFloat = { _, _ in
            measuredCount += 1
            return 20
        }
        let fits = PutboardTabLayout.fits(
            putboards: boards,
            editingPutboardID: nil,
            leadingWidth: 28,
            availableWidth: 250,
            scale: 1,
            measureText: measure
        )
        #expect(!fits)
        #expect(measuredCount == 3)
        #expect(measuredCount < boards.count)
    }

    @Test func fitDetectionSkipsMeasurementWhenChromeAlreadyOverflows() {
        let boards = (0..<20).map { board("Board \($0)") }
        var measuredCount = 0
        let fits = PutboardTabLayout.fits(
            putboards: boards,
            editingPutboardID: nil,
            leadingWidth: 224,
            availableWidth: 200,
            scale: 1,
            measureText: { _, _ in
                measuredCount += 1
                return 10
            }
        )
        #expect(!fits)
        #expect(measuredCount == 0)
    }

    @Test func transitionBetweenFitAndOverflowKeepsEditingDraftAndActiveID() {
        let activeID = UUID()
        let editingID = UUID()
        let initial = [
            board("Clipboard History", id: PutboardIdentifiers.clipboardHistory),
            board("Alpha", id: activeID),
            board("Beta", id: editingID),
        ]
        let measure: (String, CGFloat) -> CGFloat = { name, scale in
            CGFloat(name.count) * 8 * scale
        }
        let availableWidth: CGFloat = 420
        let fitsInitially = PutboardTabLayout.fits(
            putboards: initial,
            editingPutboardID: nil,
            leadingWidth: 28,
            availableWidth: availableWidth,
            scale: 1,
            measureText: measure
        )
        #expect(fitsInitially)

        var draft = PutboardRenameDraft()
        draft.sync(editingBoardID: editingID, putboards: initial)
        draft.name = "Beta in progress"

        let overflow =
            initial
            + (0..<12).map { board("Long custom Putboard \($0)") }
        let fitsAfterGrowth = PutboardTabLayout.fits(
            putboards: overflow,
            editingPutboardID: editingID,
            leadingWidth: 28,
            availableWidth: availableWidth,
            scale: 1,
            measureText: measure
        )
        #expect(!fitsAfterGrowth)

        // Crossing the layout boundary keeps the active and editing identities
        // and must not reset the in-progress rename draft.
        draft.sync(editingBoardID: editingID, putboards: overflow)
        #expect(draft.boardID == editingID)
        #expect(draft.name == "Beta in progress")
        #expect(activeID != editingID)

        let fitsAfterShrinking = PutboardTabLayout.fits(
            putboards: initial,
            editingPutboardID: nil,
            leadingWidth: 28,
            availableWidth: availableWidth,
            scale: 1,
            measureText: measure
        )
        #expect(fitsAfterShrinking)
        draft.sync(editingBoardID: editingID, putboards: initial)
        #expect(draft.name == "Beta in progress")
    }

    @Test func renameDraftResetsOnlyForANewEditingSession() {
        let alpha = board("Alpha")
        let beta = board("Beta")
        var draft = PutboardRenameDraft()

        draft.sync(editingBoardID: alpha.id, putboards: [alpha, beta])
        #expect(draft.boardID == alpha.id)
        #expect(draft.name == "Alpha")
        draft.name = "Alpha typed"

        draft.sync(editingBoardID: alpha.id, putboards: [alpha, beta])
        #expect(draft.name == "Alpha typed")

        draft.sync(editingBoardID: nil, putboards: [alpha, beta])
        #expect(draft.boardID == nil)
        #expect(draft.name == "")

        draft.sync(editingBoardID: beta.id, putboards: [alpha, beta])
        #expect(draft.boardID == beta.id)
        #expect(draft.name == "Beta")
    }

    @Test func activeTabChangeDoesNotAffectTabWidthsOrFit() {
        let boards = [
            board("Clipboard History", id: PutboardIdentifiers.clipboardHistory),
            board("Alpha"),
            board("Beta"),
        ]
        let measure: (String, CGFloat) -> CGFloat = { name, _ in
            CGFloat(name.count) * 9
        }
        let overlay = OverlayStore(loader: LocalRegisterLoader())
        overlay.setPutboards(boards)
        overlay.setActivePutboardID(boards[0].id)
        let widths = overlay.putboards.map {
            PutboardTabLayout.tabWidth(
                name: $0.name,
                isEditing: false,
                scale: 1,
                measureText: measure
            )
        }
        let fitsBefore = PutboardTabLayout.fits(
            putboards: overlay.putboards,
            editingPutboardID: nil,
            leadingWidth: 28,
            availableWidth: 400,
            scale: 1,
            measureText: measure
        )

        overlay.selectPutboard(id: boards[2].id)
        #expect(overlay.activePutboardID == boards[2].id)
        let widthsAfter = overlay.putboards.map {
            PutboardTabLayout.tabWidth(
                name: $0.name,
                isEditing: false,
                scale: 1,
                measureText: measure
            )
        }
        let fitsAfter = PutboardTabLayout.fits(
            putboards: overlay.putboards,
            editingPutboardID: nil,
            leadingWidth: 28,
            availableWidth: 400,
            scale: 1,
            measureText: measure
        )
        #expect(widths == widthsAfter)
        #expect(fitsBefore == fitsAfter)
    }

    @Test func lockedTabReservesLockIconWidthAndUpdatesFit() {
        let board = PutboardSnapshot(
            id: UUID(),
            name: "Private",
            colorName: PutboardPalette.red.rawValue,
            orderIndex: 1
        )
        let measure: (String, CGFloat) -> CGFloat = { _, _ in 50 }
        let unlocked = PutboardTabLayout.tabWidth(
            name: board.name,
            isEditing: false,
            scale: 1,
            measureText: measure
        )
        let locked = PutboardTabLayout.tabWidth(
            name: board.name,
            isEditing: false,
            isLocked: true,
            scale: 1,
            measureText: measure
        )
        #expect(
            locked
                == unlocked + PutboardTabLayout.contentSpacing
                + PutboardTabLayout.lockIconWidth
        )

        let boards = [PutboardSnapshot.clipboardHistory(), board]
        let chrome =
            28 + PutboardTabLayout.outerSpacing * 2 + PutboardTabLayout.plusWidth
        let unlockedHistoryWidth = PutboardTabLayout.tabWidth(
            name: "Clipboard History",
            isEditing: false,
            scale: 1,
            measureText: measure
        )
        let available =
            chrome + unlockedHistoryWidth + PutboardTabLayout.tabSpacing + unlocked + 2
        #expect(
            PutboardTabLayout.fits(
                putboards: boards,
                editingPutboardID: nil,
                leadingWidth: 28,
                availableWidth: available,
                scale: 1,
                measureText: measure
            )
        )
        #expect(
            !PutboardTabLayout.fits(
                putboards: boards,
                editingPutboardID: nil,
                lockedPutboardIDs: [board.id],
                leadingWidth: 28,
                availableWidth: available,
                scale: 1,
                measureText: measure
            )
        )
    }
}
