import AppKit
import CoreGraphics
import Foundation

/// Lightweight width and fit calculations for the RegisterBin tab strip.
///
/// Tab widths come from names and fixed accessory metrics instead of
/// constructing full tab views. Fit detection stops measuring as soon as the
/// available width is exceeded, and the overflowing lazy row only measures the
/// tabs it actually creates.
enum RegisterBinTabLayout {
    static let iconWidth: CGFloat = 13
    static let lockIconWidth: CGFloat = 10
    static let horizontalPadding: CGFloat = 12
    static let contentSpacing: CGFloat = 6
    static let tabSpacing: CGFloat = 4
    static let outerSpacing: CGFloat = 8
    static let plusWidth: CGFloat = 28
    static let edgeFadeWidth: CGFloat = 20
    static let baseFontSize: CGFloat = 13
    static let nameFieldWidth: CGFloat = 120
    static let colorDotWidth: CGFloat = 11
    static let colorDotSpacing: CGFloat = 4
    static let colorChoiceCount = RegisterBinPalette.allCases.count

    static var editingAccessoryWidth: CGFloat {
        editingAccessoryWidth(showsColorChoices: true)
    }

    static func editingAccessoryWidth(showsColorChoices: Bool) -> CGFloat {
        let dots: CGFloat
        if showsColorChoices {
            dots =
                CGFloat(colorChoiceCount) * colorDotWidth
                + CGFloat(max(0, colorChoiceCount - 1)) * colorDotSpacing
        } else {
            dots = 0
        }
        let dotsGap = showsColorChoices ? contentSpacing : 0
        return iconWidth
            + contentSpacing
            + nameFieldWidth
            + dotsGap
            + dots
            + horizontalPadding * 2
    }

    static func textWidth(
        for name: String,
        scale: CGFloat = 1
    ) -> CGFloat {
        let font = NSFont.systemFont(
            ofSize: baseFontSize * scale,
            weight: .medium
        )
        let width = (name as NSString).size(
            withAttributes: [.font: font]
        ).width
        return ceil(width)
    }

    static func tabWidth(
        name: String,
        isEditing: Bool,
        isLocked: Bool = false,
        showsColorChoices: Bool = true,
        scale: CGFloat = 1
    ) -> CGFloat {
        tabWidth(
            name: name,
            isEditing: isEditing,
            isLocked: isLocked,
            showsColorChoices: showsColorChoices,
            scale: scale,
            measureText: { textWidth(for: $0, scale: $1) }
        )
    }

    static func tabWidth(
        name: String,
        isEditing: Bool,
        isLocked: Bool = false,
        showsColorChoices: Bool = true,
        scale: CGFloat,
        measureText: (String, CGFloat) -> CGFloat
    ) -> CGFloat {
        if isEditing {
            return editingAccessoryWidth(showsColorChoices: showsColorChoices)
        }
        let text = ceil(measureText(name, scale))
        let lockAccessory =
            isLocked ? contentSpacing + lockIconWidth : 0
        return iconWidth + contentSpacing + text + lockAccessory + horizontalPadding * 2
    }

    static func fits(
        registerBins: [RegisterBinSnapshot],
        editingRegisterBinID: UUID?,
        lockedRegisterBinIDs: Set<UUID> = [],
        leadingWidth: CGFloat,
        availableWidth: CGFloat
    ) -> Bool {
        fits(
            registerBins: registerBins,
            editingRegisterBinID: editingRegisterBinID,
            lockedRegisterBinIDs: lockedRegisterBinIDs,
            leadingWidth: leadingWidth,
            availableWidth: availableWidth,
            scale: 1,
            measureText: { textWidth(for: $0, scale: $1) }
        )
    }

    static func fits(
        registerBins: [RegisterBinSnapshot],
        editingRegisterBinID: UUID?,
        lockedRegisterBinIDs: Set<UUID> = [],
        leadingWidth: CGFloat,
        availableWidth: CGFloat,
        scale: CGFloat,
        measureText: (String, CGFloat) -> CGFloat
    ) -> Bool {
        let chrome =
            leadingWidth + outerSpacing + outerSpacing + plusWidth
        let availableForTabs = availableWidth - chrome
        guard !registerBins.isEmpty else { return chrome <= availableWidth }
        guard availableForTabs >= 0 else { return false }

        var used: CGFloat = 0
        for (index, board) in registerBins.enumerated() {
            let width = tabWidth(
                name: board.name,
                isEditing: board.id == editingRegisterBinID,
                isLocked: lockedRegisterBinIDs.contains(board.id),
                showsColorChoices: board.isCustom,
                scale: scale,
                measureText: measureText
            )
            used += index == 0 ? width : tabSpacing + width
            if used > availableForTabs {
                return false
            }
        }
        return true
    }
}
