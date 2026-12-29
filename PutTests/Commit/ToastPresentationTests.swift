import AppKit
import Carbon
import CoreGraphics
import SwiftUI
import Testing

@testable import Put

struct ToastPresentationTests {
    @Test func copyOnlyToastTimingAndKeycapMatchSpec() {
        let toast = ToastSpec.copyOnly
        #expect(toast.message == "Snippet put on system clipboard")
        #expect(toast.keycap == "⌘V")
        #expect(toast.fadeIn == 0.15)
        #expect(toast.hold == 2.0)
        #expect(toast.fadeOut == 0.3)
        #expect(abs(toast.totalDuration - 2.45) < 0.0001)
        #expect(toast.accessibilityAnnouncement.contains("Snippet put on system clipboard"))
    }

    @Test func toastLayoutIsTopCenterJustBelowMenuBar() {
        let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)
        let visible = CGRect(x: 0, y: 0, width: 1440, height: 875)
        let frame = ToastLayout.frame(forScreenFrame: screen, visibleFrame: visible)
        #expect(frame.midX == screen.midX)
        #expect(frame.maxY == visible.maxY - ToastLayout.topMargin)
        #expect(frame.width == ToastLayout.size.width)
        #expect(frame.height == ToastLayout.size.height)

        let offsetScreen = CGRect(x: -1280, y: 100, width: 1280, height: 1024)
        let offsetVisible = CGRect(x: -1280, y: 100, width: 1280, height: 999)
        let offsetFrame = ToastLayout.frame(
            forScreenFrame: offsetScreen,
            visibleFrame: offsetVisible
        )
        #expect(offsetFrame.midX == offsetScreen.midX)
        #expect(offsetFrame.maxY == offsetVisible.maxY - ToastLayout.topMargin)
    }
}
