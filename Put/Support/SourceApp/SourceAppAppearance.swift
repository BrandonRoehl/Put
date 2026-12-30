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
}
