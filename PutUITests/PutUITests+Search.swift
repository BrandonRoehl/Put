import Foundation
import Testing
import XCUIAutomation

@MainActor
extension PutUITests {
	@Test func dismissingSuggestionsSearchesForTheLiteralToken() throws {
		let app = XCUIApplication()
		app.launchArguments = ["--ui-testing", "--ui-testing-drag"]
		app.launch()
		defer { app.terminate() }

		let alpha = app.buttons.matching(
			NSPredicate(format: "label CONTAINS %@", "Drag Alpha")
		).firstMatch
		try #require(alpha.waitForExistence(timeout: 10))
		app.buttons["Search"].click()
		let field = app.textFields["Search Registers"]
		try #require(field.waitForExistence(timeout: 5))
		field.typeText("UI test app:Dra")
		let suggestion = app.staticTexts["Drag Alpha"]
		try #require(suggestion.waitForExistence(timeout: 5))

		field.typeKey(.escape, modifierFlags: [])

		try #require(suggestion.waitForNonExistence(timeout: 5))
		try #require(alpha.waitForNonExistence(timeout: 5))
		#expect(field.value as? String == "UI test app:Dra")

		field.typeKey(.escape, modifierFlags: [])
		try #require(field.waitForNonExistence(timeout: 5))
		#expect(alpha.waitForExistence(timeout: 5))
	}

	@Test func searchedPreviewScrollsToTheLateMatch() throws {
		let app = XCUIApplication()
		app.launchArguments = ["--ui-testing", "--ui-testing-long-preview"]
		app.launch()
		defer { app.terminate() }

		let card = app.buttons.matching(
			NSPredicate(format: "label CONTAINS %@", "Long Preview")
		).firstMatch
		try #require(card.waitForExistence(timeout: 10))
		app.buttons["Search"].click()
		let field = app.textFields["Search Registers"]
		try #require(field.waitForExistence(timeout: 5))
		field.typeText("late match marker")
		field.typeKey(.return, modifierFlags: [])
		app.typeKey(.space, modifierFlags: [])

		let match = app.staticTexts["late match marker"].firstMatch
		try #require(match.wait(for: \.isHittable, toEqual: true, timeout: 10))
		app.typeKey(.escape, modifierFlags: [])
		#expect(match.waitForNonExistence(timeout: 5))
	}

	@Test
	func overflowingSearchChipsKeepTheEditorFocusedAndTheFirstBinClickable()
		throws
	{
		let app = XCUIApplication()
		app.launchArguments = ["--ui-testing", "--ui-testing-overflow"]
		app.launch()
		defer { app.terminate() }

		let history = app.buttons["Clipboard History"]
		try #require(history.waitForExistence(timeout: 10))
		app.buttons["Search"].click()
		let field = app.textFields["Search Registers"]
		try #require(field.waitForExistence(timeout: 5))

		for kind in ["Text", "Link", "Image", "Files"] {
			app.typeText("kind:\(kind)")
			try #require(app.staticTexts[kind].waitForExistence(timeout: 5))
			app.typeKey(.return, modifierFlags: [])
		}
		app.typeText("find this")
		#expect(field.value as? String == "find this")

		let clear = app.buttons["Clear search"]
		try #require(clear.waitForExistence(timeout: 5))
		#expect(clear.frame.maxX < history.frame.minX)
		history.rightClick()
		let rename = app.menuItems.matching(
			NSPredicate(format: "title == %@", "Rename")
		).firstMatch
		#expect(rename.waitForExistence(timeout: 5))
	}

	@Test func clearingSearchTextAndResettingFiltersAreIndependent() throws {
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
		let search = app.buttons["Search"]
		let field = app.textFields["Search Registers"]
		let filters = app.buttons.matching(
			NSPredicate(format: "label BEGINSWITH %@", "Search filters")
		).firstMatch
		let sourceApp = app.checkBoxes["Drag Alpha"]
		try #require(beta.waitForExistence(timeout: 10))
		search.click()
		filters.click()
		try #require(sourceApp.waitForExistence(timeout: 5))
		sourceApp.click()
		try #require(beta.waitForNonExistence(timeout: 5))
		#expect(alpha.exists)

		filters.click()
		field.click()
		field.typeText("z")
		try #require(alpha.waitForNonExistence(timeout: 5))
		field.typeKey(.delete, modifierFlags: [])
		try #require(alpha.waitForExistence(timeout: 5))
		#expect(!beta.exists)

		let clear = app.buttons["Clear search"]
		#expect(!clear.exists)
		field.typeText("z")
		try #require(alpha.waitForNonExistence(timeout: 5))
		clear.click()
		try #require(alpha.waitForExistence(timeout: 5))
		#expect(!beta.exists)
		#expect(!clear.exists)

		field.click()
		field.typeText("z")
		filters.click()
		let reset = app.buttons["Reset search filters"]
		try #require(reset.waitForExistence(timeout: 5))
		reset.click()
		#expect(!reset.isEnabled)
		filters.click()
		#expect(field.value as? String == "z")
		clear.click()
		#expect(beta.waitForExistence(timeout: 5))
		#expect(alpha.exists)
		#expect(field.exists)
	}
}
