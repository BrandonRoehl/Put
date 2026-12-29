import AppKit
import Carbon
import CoreGraphics
import Testing

@testable import Put

@MainActor
struct SourceAppAppearanceTests {
    private func solidImage(_ color: NSColor) -> NSImage {
        let image = NSImage(size: NSSize(width: 32, height: 32))
        image.lockFocus()
        color.setFill()
        NSRect(x: 0, y: 0, width: 32, height: 32).fill()
        image.unlockFocus()
        return image
    }

    @Test func missingOrUnusableIconFallsBackToNeutralGrayTint() {
        #expect(SourceAppTintResolver.tint(for: nil) == .neutralGray)
        #expect(
            SourceAppTintResolver.tint(forBundleID: "com.example.not-installed")
                == .neutralGray
        )
        #expect(
            SourceAppTintResolver.tint(for: solidImage(.white))
                == .neutralGray
        )
        #expect(
            SourceAppTintResolver.tint(for: solidImage(.gray))
                == .neutralGray
        )
    }

    @Test func coloredIconDerivesPastelTintFromDominantColor() {
        let tint = SourceAppTintResolver.tint(for: solidImage(.systemRed))
        #expect(tint != .neutralGray)
        #expect(tint.red > tint.green)
        #expect(tint.red > tint.blue)
        #expect(tint.green > 0.1)
        #expect(tint.red <= 1 && tint.green >= 0 && tint.blue >= 0)
    }

    @Test func iconResolverAlwaysReturnsAnIconWithGenericFallback() {
        #expect(SourceAppIconResolver.iconIfInstalled(forBundleID: nil) == nil)
        #expect(SourceAppIconResolver.iconIfInstalled(forBundleID: "com.example.missing") == nil)
        #expect(SourceAppIconResolver.icon(forBundleID: nil).size.width > 0)
        #expect(SourceAppIconResolver.icon(forBundleID: "com.example.missing").size.width > 0)
        #expect(SourceAppIconResolver.fallbackIcon().size.width > 0)
    }
}

@MainActor
struct AppBrandingTests {
    @Test func registerStackAppIconIsBundled() throws {
        let info = try #require(Bundle.main.infoDictionary)
        #expect(info["CFBundleIconFile"] as? String == "AppIcon")
        #expect(info["CFBundleIconName"] as? String == "AppIcon")
        #expect(Bundle.main.path(forResource: "AppIcon", ofType: "icns") != nil)
    }

    @Test func registerStackTitlebarUsesCustomTemplateAsset() throws {
        let image = try #require(AppSymbols.appTitlebarImage(pointSize: 18))
        #expect(AppSymbols.appTitlebarImageName == "AppTitlebar")
        #expect(image.isTemplate)
        #expect(image.size.width == 18)
        #expect(image.size.height == 18)
        #expect(image.accessibilityDescription == "Put")
    }

    @Test func accentMatchesRegisterStackPurple() throws {
        let accent = try #require(NSColor(named: "AccentColor"))
        let color = try #require(accent.usingColorSpace(.sRGB))
        #expect(abs(color.redComponent - 128.0 / 255.0) < 0.002)
        #expect(abs(color.greenComponent - 85.0 / 255.0) < 0.002)
        #expect(abs(color.blueComponent - 233.0 / 255.0) < 0.002)
        #expect(color.alphaComponent == 1)
    }
}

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

struct HotKeyAndTimeTests {
    @Test func defaultActivatePutIsShiftCommandV() {
        let binding = HotKeyBinding.activatePutDefault
        #expect(binding.keyCode == UInt32(kVK_ANSI_V))
        #expect(binding.modifiers == UInt32(cmdKey | shiftKey))
        #expect(binding.displayString == "⇧⌘V")
    }

    @Test func relativeCaptureTimeShowsJustNowForRecentCopies() {
        let now = CaptureTestSupport.baseTime
        #expect(RelativeCaptureTime.text(for: nil, relativeTo: now) == "")
        #expect(
            RelativeCaptureTime.text(for: now.addingTimeInterval(-5), relativeTo: now)
                == "Just now"
        )
        #expect(
            RelativeCaptureTime.text(for: now.addingTimeInterval(-59), relativeTo: now)
                == "Just now"
        )
        #expect(
            RelativeCaptureTime.text(for: now.addingTimeInterval(-120), relativeTo: now)
                != "Just now"
        )
    }
}

struct PasteboardSnapshotTests {
    @Test func plainTextProjectionUsesItemOrderAndPlainTextPriority() {
        let snapshot = PasteboardSnapshot(
            items: [
                PasteboardItemSnapshot(
                    representations: [
                        PasteboardRepresentationSnapshot(
                            type: PasteboardTypeName.utf8PlainText,
                            data: Data("first".utf8)
                        ),
                        PasteboardRepresentationSnapshot(
                            type: PasteboardTypeName.text,
                            data: Data("ignored".utf8)
                        ),
                    ]
                ),
                PasteboardItemSnapshot(
                    representations: [
                        PasteboardRepresentationSnapshot(
                            type: "public.png",
                            data: Data([1, 2, 3])
                        )
                    ]
                ),
                PasteboardItemSnapshot(
                    representations: [
                        PasteboardRepresentationSnapshot(
                            type: PasteboardTypeName.utf8PlainText,
                            data: Data("third".utf8)
                        )
                    ]
                ),
            ]
        )
        #expect(snapshot.plainTextProjection == "first\nthird")
        #expect(snapshot.representationByteCount == 5 + 7 + 3 + 5)
        #expect(PasteboardSnapshot.plainText("solo").plainTextProjection == "solo")
        #expect(PasteboardSnapshot(items: []).isEmpty)
        #expect(PasteboardSnapshot(items: []).plainTextProjection == nil)
    }

    @Test func snapshotEncodesDecodesAndPreservesMarkers() throws {
        let snapshot = CaptureTestSupport.markerSnapshot(
            text: "data",
            marker: PasteboardTypeName.concealedMarker
        )
        let data = try JSONEncoder().encode(snapshot)
        let decoded = try JSONDecoder().decode(PasteboardSnapshot.self, from: data)
        #expect(decoded == snapshot)
        #expect(decoded.containsType(PasteboardTypeName.concealedMarker))
        #expect(!decoded.containsType(PasteboardTypeName.transientMarker))
    }
}
