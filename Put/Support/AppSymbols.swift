import AppKit

/// Shared app-branding image helpers. Content and RegisterBin iconography uses SF Symbols.
enum AppSymbols {
    static let appTitlebarImageName = "AppTitlebar"

    static func appTitlebarImage(pointSize: CGFloat, template: Bool = true) -> NSImage? {
        guard
            let source = NSImage(named: appTitlebarImageName),
            let image = source.copy() as? NSImage
        else {
            return nil
        }
        let aspectRatio = source.size.height / source.size.width
        image.size = NSSize(width: pointSize, height: pointSize * aspectRatio)
        image.isTemplate = template
        image.accessibilityDescription = "Put"
        return image
    }
}
