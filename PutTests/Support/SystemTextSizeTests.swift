import Foundation
import Testing

@testable import Put

struct SystemTextSizeTests {
    @Test func defaultCategoryUsesBaselineScale() {
        #expect(SystemTextSize.scale(forCategory: "DEFAULT") == 1)
        #expect(SystemTextSize.scale(forCategory: "L") == 1)
    }

    @Test func namedCategoriesMapToExamplePointSizes() {
        #expect(abs(SystemTextSize.scale(forCategory: "XXXS") - 9.0 / 14.0) < 0.0001)
        #expect(abs(SystemTextSize.scale(forCategory: "XXXL") - 17.0 / 14.0) < 0.0001)
        #expect(abs(SystemTextSize.scale(forCategory: "AX3") - 29.0 / 14.0) < 0.0001)
        #expect(abs(SystemTextSize.scale(forCategory: "AX5") - 42.0 / 14.0) < 0.0001)
    }

    @Test func perAppCategoryOverridesGlobalCategory() {
        let categories: [String: Any] = [
            "global": "AX3",
            "com.brandonroehl.Put": "XL",
        ]
        #expect(
            SystemTextSize.resolvedCategory(
                from: categories,
                bundleID: "com.brandonroehl.Put"
            ) == "XL"
        )
    }

    @Test func useGlobalOrCustomFallsBackToGlobalCategory() {
        let categories: [String: Any] = [
            "global": "AX3",
            "com.brandonroehl.Put": "UseGlobal",
        ]
        #expect(
            SystemTextSize.resolvedCategory(
                from: categories,
                bundleID: "com.brandonroehl.Put"
            ) == "AX3"
        )

        let custom: [String: Any] = [
            "global": "XL",
            "com.brandonroehl.Put": "Custom",
        ]
        #expect(
            SystemTextSize.resolvedCategory(
                from: custom,
                bundleID: "com.brandonroehl.Put"
            ) == "XL"
        )
    }

    @Test func missingCategoryFallsBackToDefault() {
        #expect(
            SystemTextSize.resolvedCategory(
                from: [:],
                bundleID: "com.brandonroehl.Put"
            ) == "DEFAULT"
        )
    }
}
