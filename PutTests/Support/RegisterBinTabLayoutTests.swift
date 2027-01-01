import CoreGraphics
import Foundation
import Testing

@testable import Put

struct RegisterBinTabLayoutTests {
    private func board(
        _ name: String,
        id: UUID = UUID()
    ) -> RegisterBinSnapshot {
        RegisterBinSnapshot(id: id, name: name)
    }

    private func fixedMeasure(_ width: CGFloat) -> (String, CGFloat) -> CGFloat {
        { _, _ in width }
    }

    @Test func fitThresholdIncludesExactWidthAndRejectsOnePointLess() {
        let boards = [board("One")]
        let tabWidth = RegisterBinTabLayout.tabWidth(
            name: "One",
            isEditing: false,
            scale: 1,
            measureText: fixedMeasure(10)
        )
        let leadingWidth: CGFloat = 28
        let chrome =
            leadingWidth + RegisterBinTabLayout.outerSpacing * 2
            + RegisterBinTabLayout.plusWidth
        let exactWidth = chrome + tabWidth

        #expect(
            RegisterBinTabLayout.fits(
                registerBins: boards,
                editingRegisterBinID: nil,
                leadingWidth: leadingWidth,
                availableWidth: exactWidth,
                scale: 1,
                measureText: fixedMeasure(10)
            )
        )
        #expect(
            !RegisterBinTabLayout.fits(
                registerBins: boards,
                editingRegisterBinID: nil,
                leadingWidth: leadingWidth,
                availableWidth: exactWidth - 0.5,
                scale: 1,
                measureText: fixedMeasure(10)
            )
        )
    }

    @Test func fitIncludesTabSpacingBetweenEachTab() {
        let boards = [board("A"), board("B"), board("C")]
        let tabWidth = RegisterBinTabLayout.tabWidth(
            name: "A",
            isEditing: false,
            scale: 1,
            measureText: fixedMeasure(10)
        )
        let leadingWidth: CGFloat = 28
        let chrome =
            leadingWidth + RegisterBinTabLayout.outerSpacing * 2
            + RegisterBinTabLayout.plusWidth
        let exactWidth =
            chrome + tabWidth * 3 + RegisterBinTabLayout.tabSpacing * 2

        #expect(
            RegisterBinTabLayout.fits(
                registerBins: boards,
                editingRegisterBinID: nil,
                leadingWidth: leadingWidth,
                availableWidth: exactWidth,
                scale: 1,
                measureText: fixedMeasure(10)
            )
        )
        #expect(
            !RegisterBinTabLayout.fits(
                registerBins: boards,
                editingRegisterBinID: nil,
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
        let shortWidth = RegisterBinTabLayout.tabWidth(
            name: "A",
            isEditing: false,
            scale: 1,
            measureText: measure
        )
        let longWidth = RegisterBinTabLayout.tabWidth(
            name: "A much longer Bin name",
            isEditing: false,
            scale: 1,
            measureText: measure
        )
        let scaledWidth = RegisterBinTabLayout.tabWidth(
            name: "A much longer Bin name",
            isEditing: false,
            scale: 2,
            measureText: measure
        )
        #expect(longWidth > shortWidth)
        #expect(scaledWidth > longWidth)

        let shortBoard = [board("A")]
        let longBoard = [board("A much longer Bin name")]
        let availableWidth = shortWidth + 120
        #expect(
            RegisterBinTabLayout.fits(
                registerBins: shortBoard,
                editingRegisterBinID: nil,
                leadingWidth: 28,
                availableWidth: availableWidth,
                scale: 1,
                measureText: measure
            )
        )
        #expect(
            !RegisterBinTabLayout.fits(
                registerBins: longBoard,
                editingRegisterBinID: nil,
                leadingWidth: 28,
                availableWidth: availableWidth,
                scale: 1,
                measureText: measure
            )
        )
        #expect(
            RegisterBinTabLayout.fits(
                registerBins: longBoard,
                editingRegisterBinID: nil,
                leadingWidth: 28,
                availableWidth: longWidth + 120,
                scale: 1,
                measureText: measure
            )
        )
        #expect(
            !RegisterBinTabLayout.fits(
                registerBins: longBoard,
                editingRegisterBinID: nil,
                leadingWidth: 28,
                availableWidth: longWidth + 120,
                scale: 2,
                measureText: measure
            )
        )
    }

    @Test func measuredTextWidthsGrowWithContentAndScale() {
        let short = RegisterBinTabLayout.tabWidth(name: "A", isEditing: false)
        let long = RegisterBinTabLayout.tabWidth(
            name: "A very long Bin name with wide characters",
            isEditing: false
        )
        let scaled = RegisterBinTabLayout.tabWidth(
            name: "A very long Bin name with wide characters",
            isEditing: false,
            scale: 2
        )
        #expect(long > short)
        #expect(scaled > long)
        #expect(scaled.isFinite)
    }

    @Test func editingTabUsesFixedAccessoryWidth() {
        let normalWidth = RegisterBinTabLayout.tabWidth(
            name: "New Bin",
            isEditing: false,
            scale: 1,
            measureText: fixedMeasure(10)
        )
        let editingWidth = RegisterBinTabLayout.tabWidth(
            name: "New Bin",
            isEditing: true,
            scale: 1,
            measureText: fixedMeasure(10)
        )
        let longEditingWidth = RegisterBinTabLayout.tabWidth(
            name: "A much longer name that should not widen the field",
            isEditing: true,
            scale: 1,
            measureText: fixedMeasure(200)
        )
        #expect(editingWidth == longEditingWidth)
        #expect(editingWidth > normalWidth)
        #expect(editingWidth == RegisterBinTabLayout.editingAccessoryWidth)

        let editingBoard = board("New Bin")
        let fitsNormal = RegisterBinTabLayout.fits(
            registerBins: [editingBoard],
            editingRegisterBinID: nil,
            leadingWidth: 28,
            availableWidth: normalWidth + 120,
            scale: 1,
            measureText: fixedMeasure(10)
        )
        let fitsEditing = RegisterBinTabLayout.fits(
            registerBins: [editingBoard],
            editingRegisterBinID: editingBoard.id,
            leadingWidth: 28,
            availableWidth: normalWidth + 120,
            scale: 1,
            measureText: fixedMeasure(10)
        )
        #expect(fitsNormal)
        #expect(!fitsEditing)
    }

    @Test func defaultBinEditingTabOmitsColorChoiceWidth() {
        let customWidth = RegisterBinTabLayout.tabWidth(
            name: "Clipboard History",
            isEditing: true,
            showsColorChoices: true,
            scale: 1,
            measureText: fixedMeasure(10)
        )
        let defaultWidth = RegisterBinTabLayout.tabWidth(
            name: "Clipboard History",
            isEditing: true,
            showsColorChoices: false,
            scale: 1,
            measureText: fixedMeasure(10)
        )
        #expect(defaultWidth < customWidth)
        #expect(
            defaultWidth
                == RegisterBinTabLayout.iconWidth
                + RegisterBinTabLayout.contentSpacing
                + RegisterBinTabLayout.nameFieldWidth
                + RegisterBinTabLayout.horizontalPadding * 2
        )
    }

    @Test func fitDetectionStopsMeasuringOnceOverflowIsKnown() {
        let boards = (0..<1_000).map { board("Board \($0)") }
        var measuredCount = 0
        let measure: (String, CGFloat) -> CGFloat = { _, _ in
            measuredCount += 1
            return 20
        }
        let fits = RegisterBinTabLayout.fits(
            registerBins: boards,
            editingRegisterBinID: nil,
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
        let fits = RegisterBinTabLayout.fits(
            registerBins: boards,
            editingRegisterBinID: nil,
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
            board("Clipboard History", id: RegisterBinIdentifiers.clipboardHistory),
            board("Alpha", id: activeID),
            board("Beta", id: editingID),
        ]
        let measure: (String, CGFloat) -> CGFloat = { name, scale in
            CGFloat(name.count) * 8 * scale
        }
        let availableWidth: CGFloat = 420
        let fitsInitially = RegisterBinTabLayout.fits(
            registerBins: initial,
            editingRegisterBinID: nil,
            leadingWidth: 28,
            availableWidth: availableWidth,
            scale: 1,
            measureText: measure
        )
        #expect(fitsInitially)

        var draft = RegisterBinRenameDraft()
        draft.sync(editingBoardID: editingID, registerBins: initial)
        draft.name = "Beta in progress"

        let overflow =
            initial
            + (0..<12).map { board("Long custom Bin \($0)") }
        let fitsAfterGrowth = RegisterBinTabLayout.fits(
            registerBins: overflow,
            editingRegisterBinID: editingID,
            leadingWidth: 28,
            availableWidth: availableWidth,
            scale: 1,
            measureText: measure
        )
        #expect(!fitsAfterGrowth)

        // Crossing the layout boundary keeps the active and editing identities
        // and must not reset the in-progress rename draft.
        draft.sync(editingBoardID: editingID, registerBins: overflow)
        #expect(draft.boardID == editingID)
        #expect(draft.name == "Beta in progress")
        #expect(activeID != editingID)

        let fitsAfterShrinking = RegisterBinTabLayout.fits(
            registerBins: initial,
            editingRegisterBinID: nil,
            leadingWidth: 28,
            availableWidth: availableWidth,
            scale: 1,
            measureText: measure
        )
        #expect(fitsAfterShrinking)
        draft.sync(editingBoardID: editingID, registerBins: initial)
        #expect(draft.name == "Beta in progress")
    }

    @Test func renameDraftResetsOnlyForANewEditingSession() {
        let alpha = board("Alpha")
        let beta = board("Beta")
        var draft = RegisterBinRenameDraft()

        draft.sync(editingBoardID: alpha.id, registerBins: [alpha, beta])
        #expect(draft.boardID == alpha.id)
        #expect(draft.name == "Alpha")
        draft.name = "Alpha typed"

        draft.sync(editingBoardID: alpha.id, registerBins: [alpha, beta])
        #expect(draft.name == "Alpha typed")

        draft.sync(editingBoardID: nil, registerBins: [alpha, beta])
        #expect(draft.boardID == nil)
        #expect(draft.name == "")

        draft.sync(editingBoardID: beta.id, registerBins: [alpha, beta])
        #expect(draft.boardID == beta.id)
        #expect(draft.name == "Beta")
    }

    @Test func activeTabChangeDoesNotAffectTabWidthsOrFit() {
        let boards = [
            board("Clipboard History", id: RegisterBinIdentifiers.clipboardHistory),
            board("Alpha"),
            board("Beta"),
        ]
        let measure: (String, CGFloat) -> CGFloat = { name, _ in
            CGFloat(name.count) * 9
        }
        let overlay = OverlayStore(loader: LocalRegisterLoader())
        overlay.setRegisterBins(boards)
        overlay.setActiveRegisterBinID(boards[0].id)
        let widths = overlay.registerBins.map {
            RegisterBinTabLayout.tabWidth(
                name: $0.name,
                isEditing: false,
                scale: 1,
                measureText: measure
            )
        }
        let fitsBefore = RegisterBinTabLayout.fits(
            registerBins: overlay.registerBins,
            editingRegisterBinID: nil,
            leadingWidth: 28,
            availableWidth: 400,
            scale: 1,
            measureText: measure
        )

        overlay.selectRegisterBin(id: boards[2].id)
        #expect(overlay.activeRegisterBinID == boards[2].id)
        let widthsAfter = overlay.registerBins.map {
            RegisterBinTabLayout.tabWidth(
                name: $0.name,
                isEditing: false,
                scale: 1,
                measureText: measure
            )
        }
        let fitsAfter = RegisterBinTabLayout.fits(
            registerBins: overlay.registerBins,
            editingRegisterBinID: nil,
            leadingWidth: 28,
            availableWidth: 400,
            scale: 1,
            measureText: measure
        )
        #expect(widths == widthsAfter)
        #expect(fitsBefore == fitsAfter)
    }

    @Test func lockedTabReservesLockIconWidthAndUpdatesFit() {
        let board = RegisterBinSnapshot(
            id: UUID(),
            name: "Private",
            colorName: RegisterBinPalette.red.rawValue,
            orderIndex: 1
        )
        let measure: (String, CGFloat) -> CGFloat = { _, _ in 50 }
        let unlocked = RegisterBinTabLayout.tabWidth(
            name: board.name,
            isEditing: false,
            scale: 1,
            measureText: measure
        )
        let locked = RegisterBinTabLayout.tabWidth(
            name: board.name,
            isEditing: false,
            isLocked: true,
            scale: 1,
            measureText: measure
        )
        #expect(
            locked
                == unlocked + RegisterBinTabLayout.contentSpacing
                + RegisterBinTabLayout.lockIconWidth
        )

        let boards = [RegisterBinSnapshot.clipboardHistory(), board]
        let chrome =
            28 + RegisterBinTabLayout.outerSpacing * 2 + RegisterBinTabLayout.plusWidth
        let unlockedHistoryWidth = RegisterBinTabLayout.tabWidth(
            name: "Clipboard History",
            isEditing: false,
            scale: 1,
            measureText: measure
        )
        let available =
            chrome + unlockedHistoryWidth + RegisterBinTabLayout.tabSpacing + unlocked + 2
        #expect(
            RegisterBinTabLayout.fits(
                registerBins: boards,
                editingRegisterBinID: nil,
                leadingWidth: 28,
                availableWidth: available,
                scale: 1,
                measureText: measure
            )
        )
        #expect(
            !RegisterBinTabLayout.fits(
                registerBins: boards,
                editingRegisterBinID: nil,
                lockedRegisterBinIDs: [board.id],
                leadingWidth: 28,
                availableWidth: available,
                scale: 1,
                measureText: measure
            )
        )
    }
}
