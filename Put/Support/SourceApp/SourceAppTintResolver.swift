@preconcurrency import AppKit
import SwiftUI

/// `@unchecked Sendable` invariant: the lock guards the cache dictionary and
/// serializes dominant-color drawing so shared cached icons are only read.
private nonisolated final class SourceAppTintCache: @unchecked Sendable {
    private let lock = NSLock()
    private var entries: [String: SourceAppTint] = [:]

    func tint(for bundleID: String, resolve: () -> SourceAppTint) -> SourceAppTint {
        lock.lock()
        defer { lock.unlock() }
        if let cached = entries[bundleID] {
            return cached
        }
        let resolved = resolve()
        entries[bundleID] = resolved
        return resolved
    }
}

/// Resolves pastel tints from Source app icons. Cache entries are lock-guarded
/// and immutable; `SourceAppAppearanceResolver` serializes card-build resolution.
nonisolated enum SourceAppTintResolver {
    static let fallback = SourceAppTint.neutralGray
    private static let cache = SourceAppTintCache()

    static func tint(forBundleID bundleID: String?) -> SourceAppTint {
        guard let bundleID else { return fallback }
        return cache.tint(for: bundleID) {
            guard let icon = SourceAppIconResolver.iconIfInstalled(forBundleID: bundleID) else {
                return fallback
            }
            return tint(for: icon)
        }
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
