import Foundation
import Observation

/// Reads the macOS Accessibility > Display > Text Size preference.
///
/// macOS does not apply Dynamic Type automatically to native third-party apps,
/// so the preference is read from `com.apple.universalaccess` and observed for
/// changes.
@MainActor
@Observable
final class SystemTextSize {
    static let shared = SystemTextSize()

    private(set) var scale: CGFloat = 1

    @ObservationIgnored private let defaults = UserDefaults(
        suiteName: "com.apple.universalaccess"
    )
    @ObservationIgnored private var observation: NSKeyValueObservation?

    private init() {
        update()
        guard let defaults else { return }
        observation = defaults.observe(\.putFontSizeCategory) { [weak self] _, _ in
            Task { @MainActor in
                self?.update()
            }
        }
    }

    private func update() {
        let categories = defaults?.dictionary(forKey: "FontSizeCategory") ?? [:]
        let bundleID = Bundle.main.bundleIdentifier ?? ""
        let category = Self.resolvedCategory(
            from: categories,
            bundleID: bundleID
        )
        scale = Self.scale(forCategory: category)
    }

    static func resolvedCategory(
        from categories: [String: Any],
        bundleID: String
    ) -> String {
        let raw = categories[bundleID] as? String
        if let raw, raw != "UseGlobal", raw != "Custom" {
            return raw
        }
        return categories["global"] as? String ?? "DEFAULT"
    }

    static func scale(forCategory category: String) -> CGFloat {
        let pointSize = categoryPointSizes[category.uppercased()] ?? defaultPointSize
        return pointSize / defaultPointSize
    }

    private static let defaultPointSize: CGFloat = 14

    private static let categoryPointSizes: [String: CGFloat] = [
        "DEFAULT": defaultPointSize,
        "XXXS": 9,
        "XXS": 10,
        "XS": 11,
        "S": 12,
        "M": 13,
        "L": defaultPointSize,
        "XL": 15,
        "XXL": 16,
        "XXXL": 17,
        "AX1": 20,
        "AX2": 24,
        "AX3": 29,
        "AX4": 35,
        "AX5": 42,
    ]
}

private extension UserDefaults {
    @objc dynamic var putFontSizeCategory: Any? {
        dictionary(forKey: "FontSizeCategory")
    }
}
