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
        #expect(
            SourceAppIconResolver.fallbackIcon()
                === SourceAppIconResolver.fallbackIcon()
        )
    }

    @Test func concurrentSourceAppResolutionReusesImmutableCachedAppearance() async {
        struct Observation: Sendable {
            var bundleID: String?
            var tint: SourceAppTint
            var iconID: ObjectIdentifier
            var iconSize: CGSize
        }

        let bundleIDs: [String?] =
            Array(repeating: "com.apple.finder", count: 8)
            + Array(repeating: "com.example.missing", count: 8)
            + Array(repeating: nil, count: 8)
        let observations = await withTaskGroup(of: Observation.self) { group in
            for bundleID in bundleIDs {
                group.addTask {
                    let appearance = SourceAppAppearanceResolver.resolve(
                        forBundleID: bundleID
                    )
                    return Observation(
                        bundleID: bundleID,
                        tint: appearance.tint,
                        iconID: ObjectIdentifier(appearance.icon.image),
                        iconSize: appearance.icon.image.size
                    )
                }
            }
            var results: [Observation] = []
            for await result in group {
                results.append(result)
            }
            return results
        }

        #expect(observations.count == bundleIDs.count)
        #expect(observations.allSatisfy { $0.iconSize.width > 0 && $0.iconSize.height > 0 })
        let installed = observations.filter { $0.bundleID == "com.apple.finder" }
        #expect(installed.count == 8)
        #expect(Set(installed.map(\.iconID)).count == 1)
        #expect(Set(installed.map(\.iconSize.width)).count == 1)
        #expect(installed.allSatisfy { $0.tint == installed.first?.tint })

        let missing = observations.filter { $0.bundleID == "com.example.missing" }
        let nilBundle = observations.filter { $0.bundleID == nil }
        #expect(missing.count == 8)
        #expect(nilBundle.count == 8)
        #expect(missing.allSatisfy { $0.tint == .neutralGray })
        #expect(nilBundle.allSatisfy { $0.tint == .neutralGray })
        #expect(Set(missing.map(\.iconID)).count == 1)
        #expect(Set(nilBundle.map(\.iconID)).count == 1)
        #expect(missing.first?.iconID == nilBundle.first?.iconID)
    }
}
