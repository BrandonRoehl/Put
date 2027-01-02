import Foundation
import Testing
import XCUIAutomation

@MainActor
extension PutUITests {
	@Test func draggingRegisterMovesItToAnotherBin() throws {
		let app = XCUIApplication()
		app.launchArguments = ["--ui-testing", "--ui-testing-drag"]
		app.launch()
		defer { app.terminate() }

		let card = app.buttons.matching(
			NSPredicate(format: "label CONTAINS %@", "Drag Alpha")
		).firstMatch
		let bin = app.buttons["UI Test Bin"]
		try #require(card.waitForExistence(timeout: 10))
		try #require(bin.waitForExistence(timeout: 10))

		card.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
			.click(
				forDuration: 0.2,
				thenDragTo: bin.coordinate(
					withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)
				)
			)

		bin.click()
		try #require(card.waitForExistence(timeout: 10))
		#expect(
			!app.buttons.matching(
				NSPredicate(format: "label CONTAINS %@", "Drag Beta")
			).firstMatch.exists
		)

		app.buttons["Clipboard History"].click()
		let remainingCard = app.buttons.matching(
			NSPredicate(format: "label CONTAINS %@", "Drag Beta")
		).firstMatch
		try #require(remainingCard.waitForExistence(timeout: 10))
		#expect(!card.exists)
	}

	@Test func draggingSelectionMovesAllSelectedRegisters() throws {
		let app = XCUIApplication()
		app.launchArguments = ["--ui-testing", "--ui-testing-drag"]
		app.launch()
		defer { app.terminate() }

		let alpha = app.buttons.matching(
			NSPredicate(format: "label CONTAINS %@", "Drag Alpha")
		).firstMatch
		let beta = app.buttons.matching(
			NSPredicate(format: "label CONTAINS %@", "Drag Beta")
		).firstMatch
		let bin = app.buttons["UI Test Bin"]
		try #require(alpha.waitForExistence(timeout: 10))
		try #require(beta.waitForExistence(timeout: 10))
		try #require(bin.waitForExistence(timeout: 10))

		app.typeKey(.rightArrow, modifierFlags: .shift)
		alpha.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
			.click(
				forDuration: 0.2,
				thenDragTo: bin.coordinate(
					withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)
				)
			)

		bin.click()
		#expect(alpha.waitForExistence(timeout: 10))
		#expect(beta.waitForExistence(timeout: 10))
		#expect(beta.frame.minX < alpha.frame.minX)
		app.buttons["Clipboard History"].click()
		#expect(!alpha.exists)
		#expect(!beta.exists)
	}

	@Test func draggingFilteredUnselectedCardMovesOnlyThatCard() throws {
		let app = XCUIApplication()
		app.launchArguments = ["--ui-testing", "--ui-testing-drag"]
		app.launch()
		defer { app.terminate() }

		let alpha = app.buttons.matching(
			NSPredicate(format: "label CONTAINS %@", "Drag Alpha")
		).firstMatch
		let beta = app.buttons.matching(
			NSPredicate(format: "label CONTAINS %@", "Drag Beta")
		).firstMatch
		let gamma = app.buttons.matching(
			NSPredicate(format: "label CONTAINS %@", "Other Gamma")
		).firstMatch
		let bin = app.buttons["UI Test Bin"]
		try #require(beta.waitForExistence(timeout: 10))
		try #require(gamma.waitForExistence(timeout: 10))
		try #require(bin.waitForExistence(timeout: 10))

		app.buttons["Search"].click()
		let field = app.textFields["Search Registers"]
		try #require(field.waitForExistence(timeout: 5))
		field.typeText("Drag ")
		try #require(alpha.waitForExistence(timeout: 5))
		try #require(beta.waitForExistence(timeout: 5))
		try #require(gamma.waitForNonExistence(timeout: 5))

		alpha.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
			.click(
				forDuration: 0.2,
				thenDragTo: bin.coordinate(
					withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)
				)
			)

		bin.click()
		#expect(alpha.waitForExistence(timeout: 10))
		#expect(!beta.exists)
		app.buttons["Clipboard History"].click()
		#expect(beta.waitForExistence(timeout: 10))
		#expect(gamma.waitForExistence(timeout: 10))
		#expect(!alpha.exists)
	}

	@Test func droppingRegisterOnItsCurrentBinKeepsOrder() throws {
		let app = XCUIApplication()
		app.launchArguments = ["--ui-testing", "--ui-testing-drag"]
		app.launch()
		defer { app.terminate() }

		let alpha = app.buttons.matching(
			NSPredicate(format: "label CONTAINS %@", "Drag Alpha")
		).firstMatch
		let beta = app.buttons.matching(
			NSPredicate(format: "label CONTAINS %@", "Drag Beta")
		).firstMatch
		let history = app.buttons["Clipboard History"]
		try #require(alpha.waitForExistence(timeout: 10))
		try #require(beta.waitForExistence(timeout: 10))
		try #require(history.waitForExistence(timeout: 10))
		try #require(beta.frame.minX < alpha.frame.minX)

		alpha.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
			.click(
				forDuration: 0.2,
				thenDragTo: history.coordinate(
					withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)
				)
			)

		#expect(alpha.exists)
		#expect(beta.exists)
		#expect(beta.frame.minX < alpha.frame.minX)
	}

	@Test func draggingTextRegisterInsertsContentIntoTextEdit() throws {
		let editor = XCUIApplication(bundleIdentifier: "com.apple.TextEdit")
		editor.activate()
		editor.typeKey("n", modifierFlags: .command)
		let textView = editor.textViews.firstMatch
		try #require(textView.waitForExistence(timeout: 10))
		try #require((textView.value as? String ?? "").isEmpty)

		let app = XCUIApplication()
		app.launchArguments = ["--ui-testing", "--ui-testing-drag"]
		app.launch()
		defer { app.terminate() }

		let card = app.buttons.matching(
			NSPredicate(format: "label CONTAINS %@", "Drag Alpha")
		).firstMatch
		try #require(card.waitForExistence(timeout: 10))
		try #require(textView.isHittable)
		card.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
			.click(
				forDuration: 0.2,
				thenDragTo: textView.coordinate(
					withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)
				)
			)

		let insertedText = textView.value as? String ?? ""
		#expect(insertedText.contains("UI test content Drag Alpha"))
		#expect(!insertedText.contains("UI test content Drag Beta"))
	}
}
