import SwiftUI

/// Shared filename row used by file cards, mixed compact previews, and the Register preview.
struct RegisterFileRow: View {
    let name: String
    let isZip: Bool
    let isMissing: Bool
    var missingReferenceIndex: Int? = nil
    var onLocate: ((Int) -> Void)? = nil
    var fontSize: CGFloat = 11
    var iconFontSize: CGFloat = 12
    var spacing: CGFloat = 6
    var horizontalPadding: CGFloat = 6
    var verticalPadding: CGFloat = 4
    var cornerRadius: CGFloat = 6
    var lineLimit: Int? = 1
    var alignment: VerticalAlignment = .center
    var foregroundOpacity: Double = 0.78
    var showsMissingStyle: Bool = true
    var includesSpacer: Bool = true
    var spacerMinLength: CGFloat = 0
    var isSelectable: Bool = false

    var body: some View {
        Group {
            if isSelectable {
                row.textSelection(.enabled)
            } else {
                row
            }
        }
    }

    private var iconName: String {
        if isMissing {
            return "exclamationmark.triangle.fill"
        }
        return isZip ? "zipper.page" : "text.rectangle.page"
    }

    private var row: some View {
        HStack(alignment: alignment, spacing: spacing) {
            Image(systemName: iconName)
                .font(.system(size: iconFontSize, weight: .medium))
                .foregroundStyle(Color.primary.opacity(foregroundOpacity))
            nameText
                .foregroundStyle(Color.primary.opacity(foregroundOpacity))
            if includesSpacer {
                Spacer(minLength: spacerMinLength)
            }
            if isMissing, let missingReferenceIndex, let onLocate {
                LocateButton { onLocate(missingReferenceIndex) }
            }
        }
        .padding(.horizontal, isMissing && showsMissingStyle ? horizontalPadding : 0)
        .padding(.vertical, isMissing && showsMissingStyle ? verticalPadding : 0)
        .background(
            isMissing && showsMissingStyle
                ? Color.orange.opacity(0.14) : Color.clear,
            in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        )
    }

    @ViewBuilder private var nameText: some View {
        if let lineLimit {
            Text(name)
                .font(.system(size: fontSize, weight: .medium))
                .lineLimit(lineLimit)
        } else {
            Text(name)
                .font(.system(size: fontSize, weight: .medium))
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
