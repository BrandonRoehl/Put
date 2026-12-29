import AppKit
import SwiftUI

/// One Register card in the overlay strip.
struct RegisterCardView: View {
    let register: RegisterSnapshot
    let isSelected: Bool
    var quickPasteBadge: String? = nil
    var plainTextModifierGlyph: String? = nil
    var missingReferences: [MissingFileReference] = []
    var onLocate: ((Int) -> Void)? = nil
    let onCommit: () -> Void

    @State private var isHovered = false

    private var cardShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: 14, style: .continuous)
    }

    private var metadata: RegisterCardMetadata {
        RegisterCardMetadata.make(
            for: register,
            quickPasteBadge: quickPasteBadge,
            plainTextModifierGlyph: plainTextModifierGlyph,
            missingReferences: missingReferences
        )
    }

    private var headerTint: SourceAppTint {
        SourceAppTintResolver.tint(forBundleID: register.sourceAppBundleID)
    }

    private var sourceAppIcon: NSImage {
        SourceAppIconResolver.icon(forBundleID: register.sourceAppBundleID)
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            preview
            footer
        }
        .background(Color.white)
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
                Text(RelativeCaptureTime.text(for: register.captureTime, relativeTo: Date()))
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
        .background(Color(nsColor: headerTint.nsColor))
    }

    private var preview: some View {
        RegisterCardPreview(register: register, metadata: metadata, onLocate: onLocate)
    }

    private var footer: some View {
        ZStack {
            Text(metadata.footerText)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Color.secondary)
            HStack(spacing: 0) {
                if let badge = metadata.quickPasteBadge {
                    Text(badge)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Color.secondary)
                        .accessibilityHidden(true)
                }
                Spacer(minLength: 0)
                if let glyph = metadata.plainTextModifierGlyph {
                    Text(glyph)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color.secondary)
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, 10)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 28)
        .background(Color.white)
    }
}
