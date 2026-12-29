import AppKit
import Foundation

/// The fixed Putboard palette. Raw values are the persisted color hex strings.
enum PutboardColor: String, CaseIterable, Sendable {
    case red = "#E5484D"
    case orange = "#F76B15"
    case yellow = "#EAB308"
    case green = "#30A46C"
    case blue = "#3E63DD"
    case purple = "#8E4EC6"
    case pink = "#E93D82"
    case gray = "#8E8E93"

    var hex: String { rawValue }

    var displayName: String {
        switch self {
        case .red: "Red"
        case .orange: "Orange"
        case .yellow: "Yellow"
        case .green: "Green"
        case .blue: "Blue"
        case .purple: "Purple"
        case .pink: "Pink"
        case .gray: "Gray"
        }
    }

    var nsColor: NSColor {
        let cleaned = String(rawValue.dropFirst())
        guard cleaned.count == 6, let value = UInt32(cleaned, radix: 16) else {
            return .systemGray
        }
        return NSColor(
            srgbRed: CGFloat((value >> 16) & 0xFF) / 255,
            green: CGFloat((value >> 8) & 0xFF) / 255,
            blue: CGFloat(value & 0xFF) / 255,
            alpha: 1
        )
    }

    init(hex: String?) {
        guard let hex else {
            self = .gray
            return
        }
        let trimmed = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleaned = trimmed.hasPrefix("#") ? String(trimmed.dropFirst()) : trimmed
        guard cleaned.count == 6 else {
            self = .gray
            return
        }
        let normalized = "#" + cleaned.uppercased()
        self = PutboardColor.allCases.first { $0.hex.uppercased() == normalized } ?? .gray
    }
}

/// Naming and color rules shared by the store, overlay, and menus.
enum PutboardRules {
    static let defaultName = "New Putboard"
    static let defaultColor: PutboardColor = .gray

    static func normalizedName(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

extension PutboardSnapshot {
    var color: PutboardColor {
        PutboardColor(hex: colorHex)
    }

    var isCustom: Bool {
        !isClipboardHistory && id != PutboardIdentifiers.clipboardHistory
    }
}

/// Empty overlay state for the active Putboard.
enum PutboardEmptyState: Equatable, Sendable {
    case clipboardHistory
    case customPutboard
    case noSearchResults

    var symbolName: String {
        switch self {
        case .clipboardHistory: "document.on.clipboard.fill"
        case .customPutboard: "clipboard.fill"
        case .noSearchResults: "magnifyingglass"
        }
    }

    var message: String {
        switch self {
        case .clipboardHistory: "Copy something and it will appear here."
        case .customPutboard: "Move Registers here to keep them."
        case .noSearchResults: "No matching Registers."
        }
    }
}
