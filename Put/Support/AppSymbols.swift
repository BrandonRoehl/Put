import AppKit

/// Shared SF Symbol helpers for app chrome.
enum AppSymbols {
    static let appSymbolName = "document.on.clipboard.fill"

    static func image(
        named name: String,
        pointSize: CGFloat,
        weight: NSFont.Weight = .regular,
        template: Bool
    ) -> NSImage? {
        let base = NSImage.SymbolConfiguration(pointSize: pointSize, weight: weight)
        let hierarchical = NSImage.SymbolConfiguration(hierarchicalColor: .labelColor)
        guard
            let image = NSImage(systemSymbolName: name, accessibilityDescription: "Put")?
                .withSymbolConfiguration(base.applying(hierarchical))
        else {
            return nil
        }
        image.isTemplate = template
        return image
    }
}
