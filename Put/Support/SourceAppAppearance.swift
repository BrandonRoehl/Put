import AppKit
import SwiftUI

/// Pastel header tint derived from a Source app icon's dominant color.
struct SourceAppTint: Equatable, Sendable {
    var red: Double
    var green: Double
    var blue: Double

    static let neutralGray = SourceAppTint(red: 0.44, green: 0.46, blue: 0.50)

    var color: Color {
        Color(red: red, green: green, blue: blue)
    }
}

/// Resolves real app icons from installed bundles with a generic fallback.
enum SourceAppIconResolver {
    static func icon(forBundleID bundleID: String?) -> NSImage {
        iconIfInstalled(forBundleID: bundleID) ?? fallbackIcon()
    }

    static func iconIfInstalled(forBundleID bundleID: String?) -> NSImage? {
        guard let bundleID,
            let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)
        else {
            return nil
        }
        return NSWorkspace.shared.icon(forFile: appURL.path)
    }

    static func fallbackIcon() -> NSImage {
        if let named = NSImage(named: NSImage.applicationIconName) {
            return named
        }
        if let symbol = NSImage(systemSymbolName: "app.fill", accessibilityDescription: "App") {
            return symbol
        }
        return NSImage(size: NSSize(width: 32, height: 32))
    }
}

/// Extracts a dominant icon color and converts it to a pastel header tint.
enum SourceAppTintResolver {
    static let fallback = SourceAppTint.neutralGray

    static func tint(forBundleID bundleID: String?) -> SourceAppTint {
        guard let icon = SourceAppIconResolver.iconIfInstalled(forBundleID: bundleID) else {
            return fallback
        }
        return tint(for: icon)
    }

    static func tint(for icon: NSImage?) -> SourceAppTint {
        guard let icon, let dominant = dominantColor(of: icon) else {
            return fallback
        }
        return pastel(from: dominant)
    }

    static func pastel(from color: SourceAppTint) -> SourceAppTint {
        let whiteMix = 0.30
        return SourceAppTint(
            red: color.red + (1 - color.red) * whiteMix,
            green: color.green + (1 - color.green) * whiteMix,
            blue: color.blue + (1 - color.blue) * whiteMix
        )
    }

    private static func dominantColor(of image: NSImage) -> SourceAppTint? {
        let width = 16
        let height = 16
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let didDraw = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard
                let baseAddress = buffer.bindMemory(to: UInt8.self).baseAddress,
                let bitmapContext = CGContext(
                    data: baseAddress,
                    width: width,
                    height: height,
                    bitsPerComponent: 8,
                    bytesPerRow: width * 4,
                    space: CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                )
            else {
                return false
            }

            NSGraphicsContext.saveGraphicsState()
            defer { NSGraphicsContext.restoreGraphicsState() }
            NSGraphicsContext.current = NSGraphicsContext(
                cgContext: bitmapContext,
                flipped: false
            )
            image.draw(
                in: NSRect(x: 0, y: 0, width: width, height: height),
                from: .zero,
                operation: .copy,
                fraction: 1
            )
            return true
        }
        guard didDraw else { return nil }

        var redTotal = 0.0
        var greenTotal = 0.0
        var blueTotal = 0.0
        var weightTotal = 0.0
        for offset in stride(from: 0, to: pixels.count, by: 4) {
            let alpha = Double(pixels[offset + 3]) / 255
            guard alpha > 0.08 else { continue }
            redTotal += Double(pixels[offset]) / 255
            greenTotal += Double(pixels[offset + 1]) / 255
            blueTotal += Double(pixels[offset + 2]) / 255
            weightTotal += alpha
        }
        guard weightTotal > 0 else { return nil }
        let dominant = SourceAppTint(
            red: redTotal / weightTotal,
            green: greenTotal / weightTotal,
            blue: blueTotal / weightTotal
        )
        guard isUsefulTintColor(dominant) else { return nil }
        return dominant
    }

    private static func isUsefulTintColor(_ color: SourceAppTint) -> Bool {
        let maxComponent = max(color.red, color.green, color.blue)
        let minComponent = min(color.red, color.green, color.blue)
        let saturation = maxComponent == 0 ? 0 : (maxComponent - minComponent) / maxComponent
        return saturation >= 0.08 && maxComponent >= 0.12 && minComponent <= 0.96
    }
}
