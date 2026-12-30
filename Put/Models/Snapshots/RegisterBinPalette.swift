import SwiftUI

/// The fixed RegisterBin palette. Raw values are the persisted color names.
enum RegisterBinPalette: String, CaseIterable, Sendable {
    case red
    case orange
    case yellow
    case green
    case blue
    case purple
    case pink
    case gray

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

    /// System color that adapts to light and dark appearances.
    var color: Color {
        switch self {
        case .red: .red
        case .orange: .orange
        case .yellow: .yellow
        case .green: .green
        case .blue: .blue
        case .purple: .purple
        case .pink: .pink
        case .gray: .gray
        }
    }

    /// Neutral graphite tint used by Clipboard History tabs.
    static let clipboardHistoryColor: Color = .secondary
}

/// Naming and color rules shared by the store, overlay, and menus.
enum RegisterBinRules {
    static let defaultName = "New Bin"
    static let defaultColor: RegisterBinPalette = .gray

    static func normalizedName(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

extension RegisterBinSnapshot {
    var color: RegisterBinPalette {
        guard let colorName, let palette = RegisterBinPalette(rawValue: colorName) else {
            return .gray
        }
        return palette
    }

    var isCustom: Bool {
        !isClipboardHistory && id != RegisterBinIdentifiers.clipboardHistory
    }
}

/// Empty overlay state for the active RegisterBin.
enum RegisterBinEmptyState: Equatable, Sendable {
    case clipboardHistory
    case customRegisterBin
    case noSearchResults

    var symbolName: String {
        switch self {
        case .clipboardHistory: "document.on.clipboard.fill"
        case .customRegisterBin: "square.stack.fill"
        case .noSearchResults: "magnifyingglass"
        }
    }

    var message: String {
        switch self {
        case .clipboardHistory: "Copy something and it will appear here."
        case .customRegisterBin: "Move Registers here to keep them."
        case .noSearchResults: "No matching Registers."
        }
    }
}
