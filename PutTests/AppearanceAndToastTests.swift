import AppKit
import Carbon
import CoreGraphics
import SwiftUI
import Testing

@testable import Put

struct SourceAppAppearanceTests {
    private func solidImage(_ color: CGColor) -> NSImage {
        let width = 32
        let height = 32
        guard
            let context = CGContext(
                data: nil,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: width * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )
        else {
            return NSImage(size: NSSize(width: width, height: height))
        }
        context.setFillColor(color)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        guard let image = context.makeImage() else {
            return NSImage(size: NSSize(width: width, height: height))
        }
        return NSImage(cgImage: image, size: NSSize(width: width, height: height))
    }

    @Test func missingOrUnusableIconFallsBackToNeutralGrayTint() {
        #expect(SourceAppTintResolver.tint(for: nil) == .neutralGray)
        #expect(
            SourceAppTintResolver.tint(forBundleID: "com.example.not-installed")
                == .neutralGray
        )
        #expect(
            SourceAppTintResolver.tint(for: solidImage(CGColor(gray: 1, alpha: 1)))
                == .neutralGray
        )
        #expect(
            SourceAppTintResolver.tint(for: solidImage(CGColor(gray: 0.5, alpha: 1)))
                == .neutralGray
        )
    }

    @Test func coloredIconDerivesPastelTintFromDominantColor() {
        let tint = SourceAppTintResolver.tint(
            for: solidImage(CGColor(srgbRed: 1, green: 0, blue: 0, alpha: 1))
        )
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
        let accent = Color("AccentColor")
        var lightEnvironment = EnvironmentValues()
        lightEnvironment.colorScheme = .light
        let light = accent.resolve(in: lightEnvironment)
        #expect(abs(light.red - 128.0 / 255.0) < 0.002)
        #expect(abs(light.green - 85.0 / 255.0) < 0.002)
        #expect(abs(light.blue - 233.0 / 255.0) < 0.002)
        #expect(light.opacity == 1)

        var darkEnvironment = EnvironmentValues()
        darkEnvironment.colorScheme = .dark
        let dark = accent.resolve(in: darkEnvironment)
        #expect(abs(dark.red - 155.0 / 255.0) < 0.002)
        #expect(abs(dark.green - 124.0 / 255.0) < 0.002)
        #expect(abs(dark.blue - 1.0) < 0.002)
        #expect(dark.opacity == 1)
    }
}

struct PutboardPaletteTests {
    @Test func paletteUsesSemanticNamesAndSystemColors() {
        #expect(
            PutboardPalette.allCases.map(\.rawValue)
                == ["red", "orange", "yellow", "green", "blue", "purple", "pink", "gray"]
        )
        #expect(
            PutboardPalette.allCases.map(\.displayName)
                == ["Red", "Orange", "Yellow", "Green", "Blue", "Purple", "Pink", "Gray"]
        )
        #expect(PutboardPalette.red.color == Color.red)
        #expect(PutboardPalette.orange.color == Color.orange)
        #expect(PutboardPalette.yellow.color == Color.yellow)
        #expect(PutboardPalette.green.color == Color.green)
        #expect(PutboardPalette.blue.color == Color.blue)
        #expect(PutboardPalette.purple.color == Color.purple)
        #expect(PutboardPalette.pink.color == Color.pink)
        #expect(PutboardPalette.gray.color == Color.gray)
        #expect(PutboardPalette(rawValue: "#E5484D") == nil)
    }

    @Test func cardColorsHaveLightAndDarkVariants() {
        var lightEnvironment = EnvironmentValues()
        lightEnvironment.colorScheme = .light
        var darkEnvironment = EnvironmentValues()
        darkEnvironment.colorScheme = .dark
        let colors = [
            CardPalette.surface,
            CardPalette.ruledPaper,
            CardPalette.imageBackground,
            CardPalette.mixedBackground,
        ]
        for color in colors {
            let light = color.resolve(in: lightEnvironment)
            let dark = color.resolve(in: darkEnvironment)
            #expect(light != dark)
            #expect(light.opacity == 1)
            #expect(dark.opacity == 1)
        }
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
