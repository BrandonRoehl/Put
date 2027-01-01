import SwiftUI

/// Visual variants for the shared filename row.
struct RegisterFileRowStyle: Sendable {
    let fontSize: CGFloat
    let iconFontSize: CGFloat
    let spacing: CGFloat
    let horizontalPadding: CGFloat
    let verticalPadding: CGFloat
    let cornerRadius: CGFloat
    let lineLimit: Int?
    let alignment: VerticalAlignment
    let foregroundOpacity: Double
    let showsMissingStyle: Bool
    let includesSpacer: Bool
    let spacerMinLength: CGFloat
    let isSelectable: Bool

    static let card = RegisterFileRowStyle(
        fontSize: 11,
        iconFontSize: 12,
        spacing: 6,
        horizontalPadding: 6,
        verticalPadding: 4,
        cornerRadius: 6,
        lineLimit: 1,
        alignment: .center,
        foregroundOpacity: 0.78,
        showsMissingStyle: true,
        includesSpacer: true,
        spacerMinLength: 0,
        isSelectable: false
    )

    static let compact = RegisterFileRowStyle(
        fontSize: 11,
        iconFontSize: 10,
        spacing: 5,
        horizontalPadding: 6,
        verticalPadding: 4,
        cornerRadius: 6,
        lineLimit: 2,
        alignment: .center,
        foregroundOpacity: 0.8,
        showsMissingStyle: false,
        includesSpacer: false,
        spacerMinLength: 0,
        isSelectable: false
    )

    static func preview(fontSize: CGFloat) -> RegisterFileRowStyle {
        RegisterFileRowStyle(
            fontSize: fontSize,
            iconFontSize: fontSize,
            spacing: 8,
            horizontalPadding: 8,
            verticalPadding: 6,
            cornerRadius: 8,
            lineLimit: nil,
            alignment: .firstTextBaseline,
            foregroundOpacity: 0.82,
            showsMissingStyle: true,
            includesSpacer: true,
            spacerMinLength: 8,
            isSelectable: true
        )
    }
}

/// Shared filename row used by file cards, mixed compact previews, and the Register preview.
struct RegisterFileRow: View {
    let name: String
    let isZip: Bool
    let isMissing: Bool
    var missingReferenceIndex: Int? = nil
    var onLocate: ((Int) -> Void)? = nil
    var style: RegisterFileRowStyle = .card
    var highlightQuery: String = ""
    var highlightRevision: UUID? = nil

    var body: some View {
        Group {
            if style.isSelectable {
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
        HStack(alignment: style.alignment, spacing: style.spacing) {
            Image(systemName: iconName)
                .font(.system(size: style.iconFontSize, weight: .medium))
                .foregroundStyle(Color.primary.opacity(style.foregroundOpacity))
            nameText
                .foregroundStyle(Color.primary.opacity(style.foregroundOpacity))
            if style.includesSpacer {
                Spacer(minLength: style.spacerMinLength)
            }
            if isMissing, let missingReferenceIndex, let onLocate {
                LocateButton { onLocate(missingReferenceIndex) }
            }
        }
        .padding(.horizontal, isMissing && style.showsMissingStyle ? style.horizontalPadding : 0)
        .padding(.vertical, isMissing && style.showsMissingStyle ? style.verticalPadding : 0)
        .background(
            isMissing && style.showsMissingStyle
                ? Color.orange.opacity(0.14) : Color.clear,
            in: RoundedRectangle(cornerRadius: style.cornerRadius, style: .continuous)
        )
    }

    @ViewBuilder private var nameText: some View {
        if let lineLimit = style.lineLimit {
            nameLabel
                .font(.system(size: style.fontSize, weight: .medium))
                .lineLimit(lineLimit)
        } else {
            nameLabel
                .font(.system(size: style.fontSize, weight: .medium))
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder private var nameLabel: some View {
        if let highlightRevision {
            RegisterSearchHighlightText(
                input: .plain(name),
                query: highlightQuery,
                revision: highlightRevision,
                characterLimit: style.lineLimit.map { $0 * RegisterCardPreview.maximumCharactersPerLine }
            )
        } else {
            Text(verbatim: name)
        }
    }
}
