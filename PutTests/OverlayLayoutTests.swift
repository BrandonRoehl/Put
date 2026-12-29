import CoreGraphics
import Testing

@testable import Put

struct OverlayLayoutTests {
    @Test func heightClampsToMinimum() {
        #expect(OverlayLayout.height(forScreenHeight: 600) == 300)
        #expect(OverlayLayout.height(forScreenHeight: 900) == 300)
    }

    @Test func heightUsesOneThirdWithinBounds() {
        #expect(OverlayLayout.height(forScreenHeight: 1080) == 360)
    }

    @Test func heightClampsToMaximum() {
        #expect(OverlayLayout.height(forScreenHeight: 1440) == 420)
        #expect(OverlayLayout.height(forScreenHeight: 2160) == 420)
    }

    @Test func frameIsBottomAnchoredAndFullWidthOnScreen() {
        let screen = CGRect(x: 1440, y: 0, width: 1920, height: 1080)
        let frame = OverlayLayout.frame(forScreenFrame: screen)
        #expect(frame == CGRect(x: 1440, y: 0, width: 1920, height: 360))
    }

    @Test func frameRespectsScreenOffsets() {
        let screen = CGRect(x: -1280, y: 180, width: 1280, height: 1024)
        let frame = OverlayLayout.frame(forScreenFrame: screen)
        #expect(frame.minX == -1280)
        #expect(frame.minY == 180)
        #expect(frame.width == 1280)
        #expect(frame.height == 341.3333333333333)
    }
}
