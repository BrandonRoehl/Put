import AppKit

/// Pastel header tint derived from a Source app icon's dominant color.
struct SourceAppTint: Equatable, Sendable {
    var red: Double
    var green: Double
    var blue: Double

    static let neutralGray = SourceAppTint(red: 0.44, green: 0.46, blue: 0.50)

    var nsColor: NSColor {
        NSColor(srgbRed: red, green: green, blue: blue, alpha: 1)
    }
}

/// Resolves real app icons from installed bundles with a generic fallback.
@MainActor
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
@MainActor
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
        guard
            let representation = NSBitmapImageRep(
                bitmapDataPlanes: nil,
                pixelsWide: width,
                pixelsHigh: height,
                bitsPerSample: 8,
                samplesPerPixel: 4,
                hasAlpha: true,
                isPlanar: false,
                colorSpaceName: .deviceRGB,
                bytesPerRow: 0,
                bitsPerPixel: 0
            )
        else {
            return nil
        }

        NSGraphicsContext.saveGraphicsState()
        guard let context = NSGraphicsContext(bitmapImageRep: representation) else {
            NSGraphicsContext.restoreGraphicsState()
            return nil
        }
        NSGraphicsContext.current = context
        image.draw(
            in: NSRect(x: 0, y: 0, width: width, height: height),
            from: .zero,
            operation: .copy,
            fraction: 1
        )
        NSGraphicsContext.restoreGraphicsState()

        var redTotal = 0.0
        var greenTotal = 0.0
        var blueTotal = 0.0
        var weightTotal = 0.0
        for y in 0..<height {
            for x in 0..<width {
                guard
                    let color = representation.colorAt(x: x, y: y)?
                        .usingColorSpace(.deviceRGB)
                else {
                    continue
                }
                let alpha = Double(color.alphaComponent)
                guard alpha > 0.08 else { continue }
                redTotal += Double(color.redComponent) * alpha
                greenTotal += Double(color.greenComponent) * alpha
                blueTotal += Double(color.blueComponent) * alpha
                weightTotal += alpha
            }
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
