import Foundation
import SwiftUI

/// Pastel header tint derived from a Source app icon's dominant color.
nonisolated struct SourceAppTint: Equatable, Sendable {
    var red: Double
    var green: Double
    var blue: Double

    static let neutralGray = SourceAppTint(red: 0.44, green: 0.46, blue: 0.50)

    var color: Color {
        Color(red: red, green: green, blue: blue)
    }

    /// Foreground color that meets text contrast on this tint.
    var foregroundColor: Color {
        whiteContrast >= blackContrast ? .white : .black
    }

    /// Contrast ratio of the chosen foreground against this tint.
    var foregroundContrastRatio: Double {
        max(whiteContrast, blackContrast)
    }

    /// Darkens the pastel tint so headers sit lower than content in dark mode.
    func resolved(in colorScheme: ColorScheme) -> SourceAppTint {
        guard colorScheme == .dark else { return self }
        let factor = 0.38
        return SourceAppTint(
            red: red * factor,
            green: green * factor,
            blue: blue * factor
        )
    }

    func color(in colorScheme: ColorScheme) -> Color {
        resolved(in: colorScheme).color
    }

    func foregroundColor(in colorScheme: ColorScheme) -> Color {
        resolved(in: colorScheme).foregroundColor
    }

    private var whiteContrast: Double {
        contrastRatio(against: 1)
    }

    private var blackContrast: Double {
        contrastRatio(against: 0)
    }

    private var relativeLuminance: Double {
        0.2126 * Self.linearComponent(red)
            + 0.7152 * Self.linearComponent(green)
            + 0.0722 * Self.linearComponent(blue)
    }

    private func contrastRatio(against foregroundLuminance: Double) -> Double {
        let light = max(relativeLuminance, foregroundLuminance)
        let dark = min(relativeLuminance, foregroundLuminance)
        return (light + 0.05) / (dark + 0.05)
    }

    private static func linearComponent(_ component: Double) -> Double {
        if component <= 0.04045 {
            return component / 12.92
        }
        return pow((component + 0.055) / 1.055, 2.4)
    }
}
