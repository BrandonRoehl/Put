import CoreGraphics
import Foundation
import Testing

@testable import Put

extension RegisterBinTabLayoutTests {
	@Test func transitionBetweenFitAndOverflowKeepsEditingDraftAndActiveID() {
		let activeID = UUID()
		let editingID = UUID()
		let initial = [
			board(
				"Clipboard History",
				id: RegisterBinIdentifiers.clipboardHistory
			),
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
			board(
				"Clipboard History",
				id: RegisterBinIdentifiers.clipboardHistory
			),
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
}
