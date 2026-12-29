import AppKit
import Carbon
import CoreGraphics
import SwiftUI
import Testing

@testable import Put

struct PutboardPaletteTests {
    @Test func paletteUsesSemanticNamesAndSystemColors() {
        #expect(
            PutboardPalette.allCases.map(\.rawValue)
                == ["red", "orange", "yellow", "green", "blue", "purple", "pink", "gray"]
        )
        #expect(
            PutboardPalette.allCases.map(\.displayName)
                == ["Red", "Orange", "Yellow", "Green", "Blue", "Purple", "Pink", "Gray"]
        )
        #expect(PutboardPalette.red.color == Color.red)
        #expect(PutboardPalette.orange.color == Color.orange)
        #expect(PutboardPalette.yellow.color == Color.yellow)
        #expect(PutboardPalette.green.color == Color.green)
        #expect(PutboardPalette.blue.color == Color.blue)
        #expect(PutboardPalette.purple.color == Color.purple)
        #expect(PutboardPalette.pink.color == Color.pink)
        #expect(PutboardPalette.gray.color == Color.gray)
        #expect(PutboardPalette(rawValue: "#E5484D") == nil)
    }

    @Test func cardColorsHaveLightAndDarkVariants() {
        var lightEnvironment = EnvironmentValues()
        lightEnvironment.colorScheme = .light
        var darkEnvironment = EnvironmentValues()
        darkEnvironment.colorScheme = .dark
        let colors = [
            CardPalette.surface,
            CardPalette.ruledPaper,
            CardPalette.imageBackground,
            CardPalette.mixedBackground,
        ]
        for color in colors {
            let light = color.resolve(in: lightEnvironment)
            let dark = color.resolve(in: darkEnvironment)
            #expect(light != dark)
            #expect(light.opacity == 1)
            #expect(dark.opacity == 1)
        }
    }
}
