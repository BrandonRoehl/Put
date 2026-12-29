import AppKit
import Testing

@testable import Put

struct OverlayPanelTests {
    @Test func panelStaysAboveDock() {
        let panel = OverlayPanel.makeOverlayPanel()
        #expect(panel.level.rawValue > 20)
        #expect(panel.level == NSWindow.Level.statusBar)
    }
}
