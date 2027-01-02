import CoreGraphics
import Foundation
import Testing

@testable import Put

extension RegisterBinTabLayoutTests {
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
			28 + RegisterBinTabLayout.outerSpacing * 2
			+ RegisterBinTabLayout.plusWidth
		let unlockedHistoryWidth = RegisterBinTabLayout.tabWidth(
			name: "Clipboard History",
			isEditing: false,
			scale: 1,
			measureText: measure
		)
		let available =
			chrome + unlockedHistoryWidth + RegisterBinTabLayout.tabSpacing
			+ unlocked + 2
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
