import AppKit
import SwiftUI

/// One Register card in the overlay strip.
struct RegisterCardView: View {
    let presentation: RegisterCardPresentation
    let isSelected: Bool
    var quickPasteBadge: String? = nil
    var plainTextModifierGlyph: String? = nil
    var onLocate: ((Int) -> Void)? = nil
    let onCommit: () -> Void

    @State private var isHovered = false

    private var metadata: RegisterCardMetadata {
        presentation.metadata
    }

    private var cardShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: 14, style: .continuous)
    }

    private var headerTint: SourceAppTint {
        SourceAppTintResolver.tint(forBundleID: presentation.sourceAppBundleID)
    }

    private var sourceAppIcon: NSImage {
        SourceAppIconResolver.icon(forBundleID: presentation.sourceAppBundleID)
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            preview
            footer
        }
        .background(CardPalette.surface)
        .clipShape(cardShape)
        .overlay {
            cardShape.strokeBorder(
                isSelected ? Color.accentColor : Color.clear,
                lineWidth: 3
            )
        }
        .shadow(
            color: Color.black.opacity(isHovered ? 0.24 : 0.16),
            radius: isHovered ? 10 : 6,
            y: isHovered ? 4 : 2
        )
        .scaleEffect(isHovered ? 1.015 : 1)
        .animation(.easeOut(duration: 0.12), value: isHovered)
        .onHover { hovering in
            isHovered = hovering
        }
        .onTapGesture {
            guard !metadata.hasMissingReference else { return }
            onCommit()
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(Text(metadata.accessibilityLabel))
        .accessibilityHint(
            Text(
                metadata.hasMissingReference
                    ? "Locate missing files before pasting"
                    : "Click to put on the system clipboard"
            )
        )
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 5) {
                    Image(systemName: metadata.symbolName)
                        .font(.system(size: 12, weight: .semibold))
                    Text(metadata.kindLabel)
                        .font(.system(size: 13, weight: .semibold))
                }
                Text(presentation.captureTimeText)
                    .font(.system(size: 11, weight: .medium))
                    .opacity(0.86)
            }
            .foregroundStyle(.white)
            Spacer(minLength: 0)
            Image(nsImage: sourceAppIcon)
                .resizable()
                .interpolation(.high)
                .frame(width: 28, height: 28)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, minHeight: 62, alignment: .topLeading)
        .background(headerTint.color)
    }

    private var preview: some View {
        RegisterCardPreview(presentation: presentation, onLocate: onLocate)
    }

    private var footer: some View {
        ZStack {
            Text(metadata.footerText)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Color.secondary)
            HStack(spacing: 0) {
                if let quickPasteBadge {
                    Text(quickPasteBadge)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Color.secondary)
                        .accessibilityHidden(true)
                }
                Spacer(minLength: 0)
                if let plainTextModifierGlyph {
                    Text(plainTextModifierGlyph)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color.secondary)
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, 10)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 28)
        .background(CardPalette.surface)
    }
}
