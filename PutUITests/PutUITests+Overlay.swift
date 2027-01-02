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

		let launchAtLogin = app.checkBoxes[
			"settings.general.launchAtLogin"
		]
		try #require(launchAtLogin.waitForExistence(timeout: 10))
		try #require(app.windows.firstMatch.waitForExistence(timeout: 5))
		let window = app.windows.firstMatch
		#expect(app.windows.count == 1)
		#expect(window.title == "General")
		#expect(window.isHittable)
		let initialFrame = window.frame
		#expect(initialFrame.width >= 520)
		#expect(initialFrame.height >= 420)

		let rulesTab = app.buttons["Rules"]
		try #require(rulesTab.waitForExistence(timeout: 5))
		rulesTab.click()

		let addApplication = app.buttons[
			"settings.rules.addApplication"
		]
		try #require(addApplication.waitForExistence(timeout: 5))
		#expect(window.title == "Rules")
		#expect(window.frame == initialFrame)

		app.typeKey("w", modifierFlags: .command)
		try #require(addApplication.waitForNonExistence(timeout: 5))
		app.typeKey(",", modifierFlags: .command)
		try #require(addApplication.waitForExistence(timeout: 10))
		#expect(!launchAtLogin.exists)
		#expect(window.title == "Rules")
		#expect(app.windows.count == 1)
		#expect(window.frame == initialFrame)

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
