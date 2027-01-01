import CoreGraphics
import Foundation
import Testing

@testable import Put

@MainActor
struct SearchFilterChipLayoutTests {
    @Test func overflowStopsMeasuringAndReusesMeasuredNames() {
        let chips = (0..<1_000).map { index in
            SearchFilterChip(value: .bin(UUID()), name: "Bin \(index)")
        }
        var measuredNames: [String] = []
        let layout = SearchFilterChipLayout(chips: chips, availableWidth: 180) { name in
            measuredNames.append(name)
            return 30
        }

        #expect(layout.overflows)
        #expect(layout.width == 180)
        #expect(measuredNames == ["Bin 0", "Bin 1", "Bin 2"])

        #expect(layout.nameWidth(at: 0, for: chips[0]) == 30)
        #expect(layout.nameWidth(at: 2, for: chips[2]) == 30)
        #expect(measuredNames == ["Bin 0", "Bin 1", "Bin 2"])
    }

    @Test func fittingChipsUseTheirNaturalWidthsAndSpacing() {
        let chips = [
            SearchFilterChip(value: .kind(.text), name: "Text"),
            SearchFilterChip(value: .kind(.files), name: "Files"),
        ]
        let layout = SearchFilterChipLayout(chips: chips, availableWidth: 180) { name in
            name == "Text" ? 20 : 25
        }

        #expect(!layout.overflows)
        #expect(layout.width == 138)
    }
}
