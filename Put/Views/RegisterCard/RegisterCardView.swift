import AppKit
import SwiftUI

/// One Register card in the overlay strip.
struct RegisterCardView: View {
    let presentation: RegisterCardPresentation
    let isSelected: Bool
    let isFocused: Bool
    var quickPasteBadge: String? = nil
    var plainTextModifierGlyph: String? = nil
    var registerBinContext: RegisterCardRegisterBinContext? = nil
    var onLocate: ((Int) -> Void)? = nil
    var searchHighlightQuery: String = ""
    let onTap: (RegisterCardTapAction) -> Void
    var previewHovered: Bool? = nil

    @State private var isHovered = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    private var metadata: RegisterCardMetadata {
        presentation.metadata
    }

    private var accessibilityLabel: String {
        guard let registerBinContext else { return metadata.accessibilityLabel }
        return "\(metadata.accessibilityLabel), \(registerBinContext.name)"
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
            Divider()
            preview
            footer
        }
        .background(CardPalette.surface)
        .clipShape(cardShape)
        .contentShape(cardShape)
        .glassEffect(.regular.interactive(), in: cardShape)
        .background {
            cardShape.inset(by: -5)
                .strokeBorder(Color.accentColor, lineWidth: 5)
                .opacity(isSelected || isFocused ? 1 : 0)
                .animation(
                    reduceMotion ? nil : .easeOut(duration: 0.18),
                    value: isSelected || isFocused
                )
        }
        .scaleEffect((previewHovered ?? isHovered) && !reduceMotion ? 1.025 : 1)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: isHovered)
        .onHover { isHovered = $0 }
        .onTapGesture {
            let flags = NSApp.currentEvent?.modifierFlags ?? NSEvent.modifierFlags
            onTap(RegisterCardTapAction.action(for: flags))
        }
        .simultaneousGesture(
            TapGesture(count: 2).onEnded {
                let flags = NSApp.currentEvent?.modifierFlags ?? NSEvent.modifierFlags
                guard !flags.contains(.command), !flags.contains(.shift),
                    !metadata.hasMissingReference
                else { return }
                onTap(.commit)
            }
        )
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityLabel(Text(accessibilityLabel))
        .accessibilityValue(Text(accessibilityStateText))
        .accessibilityHint(
            Text(
                metadata.hasMissingReference
                    ? "Locate missing files before pasting"
                    : "Click to select; double-click to put on the system clipboard"
            )
        )
        .accessibilityAction {
            guard !metadata.hasMissingReference else { return }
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
                        .font(.subheadline.weight(.semibold))
                        .frame(width: 16, height: 16)
                        .contentShape(Rectangle())
                        .help(metadata.kindLabel)
                        .accessibilityHidden(true)
                    Text(presentation.sourceAppName)
                        .font(.body.weight(.semibold))
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
                Text(presentation.captureTimeText)
                    .font(.caption.weight(.medium))
            }
            .foregroundStyle(headerTint.foregroundColor(in: colorScheme))
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 5) {
                Image(nsImage: sourceAppIcon)
                    .resizable()
                    .interpolation(.high)
                    .frame(
                        width: registerBinContext == nil ? 44 : 32,
                        height: registerBinContext == nil ? 44 : 32
                    )
                    .accessibilityHidden(true)
                if let registerBinContext {
                    registerBinChip(registerBinContext)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, minHeight: 62, alignment: .center)
        .background(headerTint.color(in: colorScheme))
    }

    private func registerBinChip(_ context: RegisterCardRegisterBinContext) -> some View {
        let tint =
            context.palette?.color
            ?? RegisterBinPalette.clipboardHistoryColor
        return HStack(spacing: 3) {
            Image(systemName: "clipboard.fill")
                .font(.caption2.weight(.semibold))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(tint)
            Text(context.name)
                .font(.caption2.weight(.semibold))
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
        RegisterCardPreview(
            presentation: presentation,
            onLocate: onLocate,
            highlightQuery: searchHighlightQuery
        )
    }

    private var footer: some View {
        ZStack {
            Text(metadata.footerText)
                .font(.caption.weight(.medium))
            HStack(spacing: 0) {
                if let quickPasteBadge {
                    Text(quickPasteBadge)
                        .font(.caption.weight(.semibold))
                        .accessibilityHidden(true)
                }
                Spacer(minLength: 0)
                if let plainTextModifierGlyph, metadata.kind != .text {
                    Image(systemName: plainTextModifierGlyph)
                        .font(.subheadline.weight(.semibold))
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, 10)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 28)
        .foregroundStyle(.secondary)
    }
}

#Preview("Register card hover") {
    let register = RegisterSnapshot(
        id: UUID(),
        registerBinID: nil,
        kind: .text,
        text: "6542B8",
        sourceAppName: "Icon Composer"
    )
    let presentation = RegisterCardPresentationBuilder.make(
        register: register,
        missingReferences: []
    ).presentation
    return HStack(spacing: 32) {
        RegisterCardView(
            presentation: presentation,
            isSelected: true,
            isFocused: true,
            onTap: { _ in },
            previewHovered: false
        )
        .frame(width: OverlayLayout.registerCardWidth, height: 340)
        RegisterCardView(
            presentation: presentation,
            isSelected: true,
            isFocused: true,
            onTap: { _ in },
            previewHovered: true
        )
        .frame(width: OverlayLayout.registerCardWidth, height: 340)
    }
    .padding(60)
    .background(Color.black.opacity(0.8))
    .preferredColorScheme(.dark)
}
