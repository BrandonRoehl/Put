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

    @Test func pastelTintForegroundMeetsContrastAcrossColors() {
        let colors = [
            (1.0, 0.0, 0.0),
            (0.0, 1.0, 0.0),
            (0.0, 0.0, 1.0),
            (1.0, 1.0, 0.0),
            (1.0, 1.0, 1.0),
            (0.0, 0.0, 0.0),
            (0.5, 0.5, 0.5),
        ]
        for (red, green, blue) in colors {
            let tint = SourceAppTintResolver.pastel(
                from: SourceAppTint(red: red, green: green, blue: blue)
            )
            #expect(tint.foregroundContrastRatio >= 4.5)
            #expect(tint.resolved(in: .dark).foregroundContrastRatio >= 4.5)
        }
        #expect(SourceAppTint.neutralGray.foregroundContrastRatio >= 4.5)
        #expect(SourceAppTint.neutralGray.resolved(in: .dark).foregroundContrastRatio >= 4.5)
    }

    @Test func iconResolverAlwaysReturnsAnIconWithGenericFallback() {
        #expect(SourceAppIconResolver.iconIfInstalled(forBundleID: nil) == nil)
        #expect(SourceAppIconResolver.iconIfInstalled(forBundleID: "com.example.missing") == nil)
        #expect(SourceAppIconResolver.icon(forBundleID: nil).size.width > 0)
        #expect(SourceAppIconResolver.icon(forBundleID: "com.example.missing").size.width > 0)
        #expect(SourceAppIconResolver.fallbackIcon().size.width > 0)
    }
}
