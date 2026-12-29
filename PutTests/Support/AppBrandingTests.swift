import AppKit
import Carbon
import CoreGraphics
import SwiftUI
import Testing

@testable import Put

struct AppBrandingTests {
    @Test func registerStackAppIconIsBundled() throws {
        let info = try #require(Bundle.main.infoDictionary)
        #expect(info["CFBundleIconFile"] as? String == "AppIcon")
        #expect(info["CFBundleIconName"] as? String == "AppIcon")
        #expect(Bundle.main.path(forResource: "AppIcon", ofType: "icns") != nil)
    }

    @Test func registerStackTitlebarUsesCustomTemplateAsset() throws {
        let image = try #require(AppSymbols.appTitlebarImage(pointSize: 18))
        #expect(AppSymbols.appTitlebarImageName == "AppTitlebar")
        #expect(image.isTemplate)
        #expect(image.size.width == 18)
        #expect(image.size.height == 18)
        #expect(image.accessibilityDescription == "Put")
    }

    @Test func accentMatchesRegisterStackPurple() throws {
        let accent = Color("AccentColor")
        var lightEnvironment = EnvironmentValues()
        lightEnvironment.colorScheme = .light
        let light = accent.resolve(in: lightEnvironment)
        #expect(abs(light.red - 128.0 / 255.0) < 0.002)
        #expect(abs(light.green - 85.0 / 255.0) < 0.002)
        #expect(abs(light.blue - 233.0 / 255.0) < 0.002)
        #expect(light.opacity == 1)

        var darkEnvironment = EnvironmentValues()
        darkEnvironment.colorScheme = .dark
        let dark = accent.resolve(in: darkEnvironment)
        #expect(abs(dark.red - 155.0 / 255.0) < 0.002)
        #expect(abs(dark.green - 124.0 / 255.0) < 0.002)
        #expect(abs(dark.blue - 1.0) < 0.002)
        #expect(dark.opacity == 1)
    }
}
