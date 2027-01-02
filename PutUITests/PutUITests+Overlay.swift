import Foundation
import Testing
import XCUIAutomation

@MainActor
extension PutUITests {
	@Test func openingSettingsDismissesOverlayAndActivatePutStillToggles()
		throws
	{
		let app = XCUIApplication()
		app.launchArguments = ["--ui-testing", "--ui-testing-activate"]
		app.launch()
		defer { app.terminate() }
		let bin = app.buttons["UI Test Bin"]
		try #require(bin.waitForExistence(timeout: 10))
		app.typeKey(",", modifierFlags: .command)
		try #require(bin.waitForNonExistence(timeout: 5))
		try #require(app.windows.firstMatch.waitForExistence(timeout: 5))

		app.typeKey("v", modifierFlags: [.command, .shift])
		try #require(bin.waitForExistence(timeout: 5))
		app.typeKey("v", modifierFlags: [.command, .shift])
		try #require(bin.waitForNonExistence(timeout: 5))
		app.typeKey("v", modifierFlags: [.command, .shift])
		try #require(bin.waitForExistence(timeout: 5))
		app.typeKey(.escape, modifierFlags: [])
		#expect(bin.waitForNonExistence(timeout: 5))
	}

	@Test func escapeDismissesOverlayAfterAnotherAppBecomesActive() throws {
		let app = XCUIApplication()
		app.launchArguments = ["--ui-testing"]
		app.launch()
		defer { app.terminate() }
		let bin = app.buttons["UI Test Bin"]
		try #require(bin.waitForExistence(timeout: 10))
		let finder = XCUIApplication(bundleIdentifier: "com.apple.finder")
		finder.activate()
		try #require(finder.wait(for: .runningForeground, timeout: 5))
		try #require(bin.exists)
		finder.typeKey(.escape, modifierFlags: [])
		#expect(bin.waitForNonExistence(timeout: 5))
	}

	@Test func appActivationKeepsOverlayUntilClickInAlreadyActiveApp() throws {
		let editor = XCUIApplication(bundleIdentifier: "com.apple.TextEdit")
		editor.activate()
		editor.typeKey("n", modifierFlags: .command)
		let document = editor.windows.firstMatch
		try #require(
			document.textViews.firstMatch.waitForExistence(timeout: 10)
		)
		let app = XCUIApplication()
		app.launchArguments = ["--ui-testing"]
		app.launch()
		defer { app.terminate() }
		let bin = app.buttons["UI Test Bin"]
		try #require(bin.waitForExistence(timeout: 10))

		editor.activate()
		try #require(editor.wait(for: .runningForeground, timeout: 5))
		#expect(bin.exists)
		document.textViews.firstMatch.coordinate(
			withNormalizedOffset: CGVector(dx: 0.5, dy: 0.1)
		).click()
		#expect(bin.waitForNonExistence(timeout: 5))
		editor.typeKey("w", modifierFlags: .command)
	}
}
