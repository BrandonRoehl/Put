import AppKit
import Testing

@testable import Put

struct SettingsSceneOpenerTests {
    @Test func resolvesOpenSettingsAction() {
        #expect(SettingsSceneOpener().isReady)
    }

    @Test func openingActivatesPutAndFocusesNewSettingsWindow() {
        let application = FakeSettingsApplication()
        let otherWindow = makeSpyWindow()
        let settingsWindow = makeSpyWindow(
            identifier: SettingsSceneOpener.settingsWindowIdentifier
        )
        application.windows = [otherWindow]
        let opener = SettingsSceneOpener(
            application: application,
            openSettingsWindow: { application.windows.append(settingsWindow) },
            scheduleAfterCurrentTurn: { _ in }
        )

        opener.open()

        #expect(application.activateCallCount >= 1)
        #expect(settingsWindow.makeKeyAndOrderFrontCallCount == 1)
        #expect(settingsWindow.orderFrontRegardlessCallCount == 1)
        #expect(otherWindow.makeKeyAndOrderFrontCallCount == 0)
        #expect(settingsWindow.collectionBehavior.contains(.moveToActiveSpace))
        #expect(settingsWindow.level == .normal)
    }

    @Test func openingRestoresHiddenAndMinimizedExistingSettingsWindow() {
        let application = FakeSettingsApplication()
        application.isHidden = true
        let settingsWindow = makeSpyWindow(
            identifier: SettingsSceneOpener.settingsWindowIdentifier
        )
        settingsWindow.setMiniaturizedForTesting()
        application.windows = [settingsWindow]
        var openSettingsCallCount = 0
        var scheduledWork: (@MainActor () -> Void)?
        let opener = SettingsSceneOpener(
            application: application,
            openSettingsWindow: { openSettingsCallCount += 1 },
            scheduleAfterCurrentTurn: { scheduledWork = $0 }
        )

        opener.open()

        #expect(openSettingsCallCount == 1)
        #expect(application.unhideCallCount == 1)
        #expect(!application.isHidden)
        #expect(application.windows.count == 1)
        #expect(settingsWindow.deminiaturizeCallCount == 1)
        #expect(!settingsWindow.isMiniaturized)
        #expect(settingsWindow.makeKeyAndOrderFrontCallCount == 1)
        #expect(scheduledWork != nil)
    }

    @Test func scheduledFollowUpFocusesSettingsWindowCreatedAfterOpenReturns() {
        let application = FakeSettingsApplication()
        let settingsWindow = makeSpyWindow(
            identifier: SettingsSceneOpener.settingsWindowIdentifier
        )
        var scheduledWork: (@MainActor () -> Void)?
        let opener = SettingsSceneOpener(
            application: application,
            openSettingsWindow: {},
            scheduleAfterCurrentTurn: { scheduledWork = $0 }
        )

        opener.open()
        #expect(settingsWindow.makeKeyAndOrderFrontCallCount == 0)

        application.windows.append(settingsWindow)
        scheduledWork?()

        #expect(settingsWindow.makeKeyAndOrderFrontCallCount == 1)
        #expect(settingsWindow.orderFrontRegardlessCallCount == 1)
        #expect(settingsWindow.collectionBehavior.contains(.moveToActiveSpace))
    }
}

private func makeSpyWindow(identifier: NSUserInterfaceItemIdentifier? = nil) -> SpySettingsWindow {
    let window = SpySettingsWindow(
        contentRect: NSRect(x: 0, y: 0, width: 200, height: 200),
        styleMask: [.titled],
        backing: .buffered,
        defer: false
    )
    window.identifier = identifier
    return window
}

private final class FakeSettingsApplication: SettingsApplicationControlling {
    var isHidden = false
    var windows: [NSWindow] = []
    private(set) var activateCallCount = 0
    private(set) var unhideCallCount = 0

    func activate(ignoringOtherApps: Bool) {
        activateCallCount += 1
    }

    func unhide(_ sender: Any?) {
        unhideCallCount += 1
        isHidden = false
    }
}

private final class SpySettingsWindow: NSWindow {
    private var isMiniaturizedForTesting = false
    private var isOnActiveSpaceForTesting = false
    private(set) var makeKeyAndOrderFrontCallCount = 0
    private(set) var orderFrontRegardlessCallCount = 0
    private(set) var deminiaturizeCallCount = 0

    override var isMiniaturized: Bool {
        isMiniaturizedForTesting
    }

    override var isOnActiveSpace: Bool {
        isOnActiveSpaceForTesting
    }

    func setMiniaturizedForTesting() {
        isMiniaturizedForTesting = true
    }

    override func makeKeyAndOrderFront(_ sender: Any?) {
        makeKeyAndOrderFrontCallCount += 1
    }

    override func orderFrontRegardless() {
        orderFrontRegardlessCallCount += 1
    }

    override func deminiaturize(_ sender: Any?) {
        deminiaturizeCallCount += 1
        isMiniaturizedForTesting = false
    }
}
