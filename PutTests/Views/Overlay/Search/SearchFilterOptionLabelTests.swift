import Foundation
import Testing

@testable import Put

struct SearchFilterOptionLabelTests {
	@Test func uniqueNamesKeepTheFullNameForAccessibilityAndHelp() {
		let names = [
			"Notes",
			"A very long Source app display name that truncates",
		]
		let labels = SearchFilterOptionLabels.labels(for: names)

		#expect(labels.map(\.accessibilityLabel) == names)
		#expect(labels.map(\.helpText) == names)
	}

	@Test func duplicateNamesGetOrdinalDisambiguatorsInListOrder() {
		let labels = SearchFilterOptionLabels.labels(for: [
			"Notes", "Safari", "Notes", "Notes",
		])

		#expect(
			labels.map(\.accessibilityLabel) == [
				"Notes, 1 of 3",
				"Safari",
				"Notes, 2 of 3",
				"Notes, 3 of 3",
			]
		)
		#expect(
			labels.map(\.helpText) == [
				"Notes (1 of 3)",
				"Safari",
				"Notes (2 of 3)",
				"Notes (3 of 3)",
			]
		)
		#expect(
			Set(labels.map(\.accessibilityLabel)).count == labels.count
		)
	}

	@Test func binRowsKeepStoreOrderStableIDsAndDuplicateLabels() {
		let history = RegisterBinSnapshot.clipboardHistory()
		let first = RegisterBinSnapshot(id: UUID(), name: "Work")
		let second = RegisterBinSnapshot(id: UUID(), name: "Work")
		let rows = SearchFilterPopoverRows.bins([history, first, second])

		#expect(rows.map(\.id) == [history.id, first.id, second.id])
		#expect(
			rows.map(\.label.accessibilityLabel) == [
				"Clipboard History",
				"Work, 1 of 2",
				"Work, 2 of 2",
			]
		)
	}

	@Test
	func hundredsOfDuplicateAndLongOptionsGetDistinctLabelsAndStableRows() {
		let names = (0..<400).map { index in
			index.isMultiple(of: 3)
				? "Shared Option \(index % 2)"
				: "A very long Source app display name \(index) that truncates in the popover"
		}
		let labels = SearchFilterOptionLabels.labels(for: names)

		#expect(labels.count == names.count)
		#expect(Set(labels.map(\.accessibilityLabel)).count == names.count)
		#expect(Set(labels.map(\.helpText)).count == names.count)

		let boards = names.enumerated().map { index, name in
			RegisterBinSnapshot(id: UUID(), name: name, orderIndex: index)
		}
		let rows = SearchFilterPopoverRows.bins(boards)
		#expect(rows.map(\.id) == boards.map(\.id))
		#expect(rows.map(\.label) == labels)
		#expect(Set(rows.map(\.label.accessibilityLabel)).count == boards.count)
	}

	@Test func sourceAppRowsKeepOptionOrderStableIDsAndDuplicateLabels() {
		let first = SearchSourceAppOption(
			id: SourceAppFilterID(bundleID: "com.example.notes"),
			displayName: "Notes"
		)
		let second = SearchSourceAppOption(
			id: SourceAppFilterID(bundleID: "com.example.notes.beta"),
			displayName: "Notes"
		)
		let third = SearchSourceAppOption(
			id: SourceAppFilterID(bundleID: "com.apple.Safari"),
			displayName: "Safari"
		)
		let rows = SearchFilterPopoverRows.sourceApps([first, second, third])

		#expect(rows.map(\.id) == [first.id, second.id, third.id])
		#expect(
			rows.map(\.label.accessibilityLabel) == [
				"Notes, 1 of 2",
				"Notes, 2 of 2",
				"Safari",
			]
		)
		#expect(
			rows.map(\.label.helpText) == [
				"Notes (1 of 2)",
				"Notes (2 of 2)",
				"Safari",
			]
		)
	}
}
