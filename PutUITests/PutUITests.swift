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
                thenDragTo: bin.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            )

        bin.click()
        try #require(card.waitForExistence(timeout: 10))
        #expect(!app.buttons.matching(
            NSPredicate(format: "label CONTAINS %@", "Drag Beta")
        ).firstMatch.exists)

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
                thenDragTo: bin.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            )

        bin.click()
        #expect(alpha.waitForExistence(timeout: 10))
        #expect(beta.waitForExistence(timeout: 10))
        app.buttons["Clipboard History"].click()
        #expect(!alpha.exists)
        #expect(!beta.exists)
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
                thenDragTo: history.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            )

        #expect(alpha.exists)
        #expect(beta.exists)
        #expect(beta.frame.minX < alpha.frame.minX)
    }

    @Test func openingSettingsDismissesOverlayAndActivatePutStillToggles() throws {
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
        try #require(document.textViews.firstMatch.waitForExistence(timeout: 10))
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
                thenDragTo: textView.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            )

        #expect((textView.value as? String)?.contains("UI test content Drag Alpha") == true)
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

    @Test func overflowingSearchChipsKeepTheEditorFocusedAndTheFirstBinClickable() throws {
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
