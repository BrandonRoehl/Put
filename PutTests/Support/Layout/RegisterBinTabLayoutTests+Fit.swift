import CoreGraphics
import Foundation
import Testing

@testable import Put

extension RegisterBinTabLayoutTests {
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
}
