import AppKit
import SwiftUI

/// One Register card in the overlay strip.
struct RegisterCardView: View {
    let presentation: RegisterCardPresentation
    let isSelected: Bool
    let isFocused: Bool
    var quickPasteBadge: String? = nil
    var plainTextModifierGlyph: String? = nil
    var putboardContext: RegisterCardPutboardContext? = nil
    var onLocate: ((Int) -> Void)? = nil
    let onTap: (RegisterCardTapAction) -> Void

    @State private var isHovered = false

    private var metadata: RegisterCardMetadata {
        presentation.metadata
    }

    private var accessibilityLabel: String {
        guard let putboardContext else { return metadata.accessibilityLabel }
        return "\(metadata.accessibilityLabel), \(putboardContext.name)"
    }

    private var cardShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: 14, style: .continuous)
    }

    private var headerTint: SourceAppTint {
        presentation.sourceAppTint
    }

    private var sourceAppIcon: NSImage {
        presentation.sourceAppIcon.image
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
            if isSelected {
                cardShape.fill(
                    Color.accentColor.opacity(isFocused ? 0.10 : 0.06)
                )
            }
        }
        .overlay {
            cardShape.strokeBorder(
                isSelected ? Color.accentColor : Color.clear,
                lineWidth: isFocused ? 3 : 2
            )
        }
        .overlay {
            if isFocused {
                cardShape
                    .inset(by: -4)
                    .strokeBorder(Color.accentColor.opacity(0.55), lineWidth: 2)
            }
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
            let flags = NSApp.currentEvent?.modifierFlags ?? NSEvent.modifierFlags
            let action = RegisterCardTapAction.action(for: flags)
            if action == .commit && metadata.hasMissingReference {
                return
            }
            onTap(action)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityLabel(Text(accessibilityLabel))
        .accessibilityValue(Text(accessibilityStateText))
        .accessibilityHint(
            Text(
                metadata.hasMissingReference
                    ? "Locate missing files before pasting"
                    : "Click to put on the system clipboard"
            )
        )
    }

    private var accessibilityStateText: String {
        RegisterCardAccessibilityState(
            isSelected: isSelected,
            isFocused: isFocused
        ).value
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
            VStack(alignment: .trailing, spacing: 5) {
                Image(nsImage: sourceAppIcon)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 28, height: 28)
                    .accessibilityHidden(true)
                if let putboardContext {
                    putboardChip(putboardContext)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, minHeight: 62, alignment: .topLeading)
        .background(headerTint.color)
    }

    private func putboardChip(_ context: RegisterCardPutboardContext) -> some View {
        let tint =
            context.palette?.color
            ?? PutboardPalette.clipboardHistoryColor
        return HStack(spacing: 3) {
            Image(systemName: "clipboard.fill")
                .font(.system(size: 9, weight: .semibold))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(tint)
            Text(context.name)
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .padding(.horizontal, 5)
        .padding(.vertical, 2)
        .frame(maxWidth: 96, alignment: .leading)
        .background(Color.white.opacity(0.18), in: Capsule())
        .accessibilityHidden(true)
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
