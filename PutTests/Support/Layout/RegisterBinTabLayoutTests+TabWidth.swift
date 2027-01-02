import CoreGraphics
import Foundation
import Testing

@testable import Put

extension RegisterBinTabLayoutTests {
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
}
