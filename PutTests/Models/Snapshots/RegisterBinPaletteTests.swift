import AppKit
import Carbon
import CoreGraphics
import SwiftUI
import Testing

@testable import Put

struct RegisterBinPaletteTests {
    @Test func paletteUsesSemanticNamesAndSystemColors() {
        #expect(
            RegisterBinPalette.allCases.map(\.rawValue)
                == ["red", "orange", "yellow", "green", "blue", "purple", "pink", "gray"]
        )
        #expect(
            RegisterBinPalette.allCases.map(\.displayName)
                == ["Red", "Orange", "Yellow", "Green", "Blue", "Purple", "Pink", "Gray"]
        )
        #expect(RegisterBinPalette.red.color == Color.red)
        #expect(RegisterBinPalette.orange.color == Color.orange)
        #expect(RegisterBinPalette.yellow.color == Color.yellow)
        #expect(RegisterBinPalette.green.color == Color.green)
        #expect(RegisterBinPalette.blue.color == Color.blue)
        #expect(RegisterBinPalette.purple.color == Color.purple)
        #expect(RegisterBinPalette.pink.color == Color.pink)
        #expect(RegisterBinPalette.gray.color == Color.gray)
        #expect(RegisterBinPalette(rawValue: "#E5484D") == nil)
    }

    @Test func cardSurfaceHasLightAndDarkVariants() {
        var lightEnvironment = EnvironmentValues()
        lightEnvironment.colorScheme = .light
        var darkEnvironment = EnvironmentValues()
        darkEnvironment.colorScheme = .dark
        let light = CardPalette.surface.resolve(in: lightEnvironment)
        let dark = CardPalette.surface.resolve(in: darkEnvironment)
        #expect(light != dark)
        #expect(light.opacity == 1)
        #expect(dark.opacity == 1)
    }
}
