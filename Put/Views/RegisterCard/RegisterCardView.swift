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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.colorScheme) private var colorScheme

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
            Rectangle()
                .fill(
                    Color.primary.opacity(
                        colorSchemeContrast == .increased ? 0.35 : 0.16
                    )
                )
                .frame(height: 1)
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
            if isSelected {
                cardShape.strokeBorder(
                    Color.accentColor,
                    lineWidth: isFocused ? 3 : 2
                )
            } else {
                cardShape.strokeBorder(
                    Color.primary.opacity(
                        colorSchemeContrast == .increased ? 0.45 : 0.16
                    ),
                    lineWidth: colorSchemeContrast == .increased ? 1.5 : 1
                )
            }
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
        .scaleEffect(reduceMotion ? 1 : (isHovered ? 1.015 : 1))
        .animation(
            reduceMotion ? nil : .easeOut(duration: 0.12),
            value: isHovered
        )
        .onHover { hovering in
            isHovered = hovering
        }
        .onTapGesture(count: 2) {
            let flags = NSApp.currentEvent?.modifierFlags ?? NSEvent.modifierFlags
            guard RegisterCardTapAction.doubleClickCommits(for: flags) else { return }
            onTap(.commit)
        }
        .onTapGesture {
            let flags = NSApp.currentEvent?.modifierFlags ?? NSEvent.modifierFlags
            onTap(RegisterCardTapAction.action(for: flags))
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityLabel(Text(accessibilityLabel))
        .accessibilityValue(Text(accessibilityStateText))
        .accessibilityHint(
            Text(
                metadata.hasMissingReference
                    ? "Locate missing files before putting on the clipboard"
                    : "Click to select. Double-click or press Return to put on the system clipboard"
            )
        )
        .accessibilityAction {
            onTap(.select)
        }
        .accessibilityAction(named: Text("Copy")) {
            onTap(.commit)
        }
    }

    private var accessibilityStateText: String {
        RegisterCardAccessibilityState(
            isSelected: isSelected,
            isFocused: isFocused
        ).value
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 5) {
                    Image(systemName: metadata.symbolName)
                        .font(.system(size: 12, weight: .semibold))
                        .frame(width: 16, height: 16)
                        .contentShape(Rectangle())
                        .help(metadata.kindLabel)
                        .accessibilityHidden(true)
                    Text(presentation.sourceAppName)
                        .font(.system(size: 13, weight: .semibold))
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
                Text(presentation.captureTimeText)
                    .font(.system(size: 11, weight: .medium))
            }
            .foregroundStyle(headerTint.foregroundColor(in: colorScheme))
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 5) {
                Image(nsImage: sourceAppIcon)
                    .resizable()
                    .interpolation(.high)
                    .frame(
                        width: putboardContext == nil ? 44 : 32,
                        height: putboardContext == nil ? 44 : 32
                    )
                    .accessibilityHidden(true)
                if let putboardContext {
                    putboardChip(putboardContext)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, minHeight: 62, alignment: .center)
        .background(headerTint.color(in: colorScheme))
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
                .foregroundStyle(headerTint.foregroundColor(in: colorScheme))
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .padding(.horizontal, 5)
        .padding(.vertical, 2)
        .frame(maxWidth: 96, alignment: .leading)
        .background(
            headerTint.foregroundColor(in: colorScheme).opacity(0.15),
            in: Capsule()
        )
        .accessibilityHidden(true)
    }

    private var preview: some View {
        RegisterCardPreview(presentation: presentation, onLocate: onLocate)
    }

    private var footer: some View {
        ZStack {
            Text(metadata.footerText)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Color.primary.opacity(0.78))
            HStack(spacing: 0) {
                if let quickPasteBadge {
                    Text(quickPasteBadge)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Color.primary.opacity(0.78))
                        .accessibilityHidden(true)
                }
                Spacer(minLength: 0)
                if let plainTextModifierGlyph {
                    Text(plainTextModifierGlyph)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color.primary.opacity(0.78))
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
