import Foundation
import Testing
import XCUIAutomation

@MainActor
struct PutUITests {
    private func openDeleteConfirmation(in app: XCUIApplication) throws {
        let bin = app.buttons["UI Test Bin"]
        try #require(bin.waitForExistence(timeout: 10))
        bin.rightClick()
        let deleteMenuItem = app.menuItems.matching(identifier: "menuAction:")
            .matching(NSPredicate(format: "title == %@", "Delete"))
            .firstMatch
        try #require(deleteMenuItem.waitForExistence(timeout: 5))
        deleteMenuItem.click()
        try #require(app.buttons["Cancel"].waitForExistence(timeout: 5))
    }

    @Test func deletingRegisterBinKeepsOverlayOpen() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing"]
        app.launch()
        defer { app.terminate() }

        try openDeleteConfirmation(in: app)
        app.buttons["Delete"].firstMatch.click()

        #expect(app.buttons["Clipboard History"].waitForExistence(timeout: 5))
        #expect(!app.buttons["UI Test Bin"].exists)
    }

    @Test func cancellingRegisterBinDeletionKeepsBinAndOverlayOpen() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing"]
        app.launch()
        defer { app.terminate() }

        try openDeleteConfirmation(in: app)
        app.buttons["Cancel"].click()

        #expect(app.buttons["Clipboard History"].waitForExistence(timeout: 5))
        #expect(app.buttons["UI Test Bin"].exists)
    }

    @Test func escapeCancelsRegisterBinDeletion() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing"]
        app.launch()
        defer { app.terminate() }

        try openDeleteConfirmation(in: app)
        app.typeKey(.escape, modifierFlags: [])

        #expect(app.buttons["Clipboard History"].waitForExistence(timeout: 5))
        #expect(app.buttons["UI Test Bin"].exists)
        #expect(!app.buttons["Cancel"].exists)
    }
}
