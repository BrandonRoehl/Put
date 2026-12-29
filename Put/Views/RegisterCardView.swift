import AppKit
import SwiftUI

/// One Register card in the overlay strip.
struct RegisterCardView: View {
    let register: RegisterSnapshot
    let isSelected: Bool
    let onCommit: () -> Void

    @State private var isHovered = false

    private var cardShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: 14, style: .continuous)
    }

    private var headerTint: SourceAppTint {
        SourceAppTintResolver.tint(forBundleID: register.sourceAppBundleID)
    }

    private var sourceAppIcon: NSImage {
        SourceAppIconResolver.icon(forBundleID: register.sourceAppBundleID)
    }

    private var kindSymbol: String {
        switch register.kind {
        case .text: "text.page"
        case .richText: "richtext.page"
        case .link: "link"
        case .image: "photo"
        case .files: "text.rectangle.page"
        }
    }

    private var kindLabel: String {
        switch register.kind {
        case .text: "Text"
        case .richText: "Rich Text"
        case .link: "Link"
        case .image: "Image"
        case .files: "File"
        }
    }

    private var characterCount: Int {
        (register.text ?? "").count
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            ruledPaperPreview
            footer
        }
        .background(Color.white)
        .clipShape(cardShape)
        .overlay {
            cardShape.strokeBorder(
                isSelected ? Color.blue : Color.clear,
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
            onCommit()
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(
            Text(
                "\(kindLabel), \(characterCount) characters, \(register.sourceAppName ?? "Unknown app")"
            )
        )
        .accessibilityHint(Text("Click to put on the system clipboard"))
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 5) {
                    Image(systemName: kindSymbol)
                        .font(.system(size: 12, weight: .semibold))
                    Text(kindLabel)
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

    private var ruledPaperPreview: some View {
        ZStack(alignment: .topLeading) {
            Color(red: 0.985, green: 0.977, blue: 0.955)
            GeometryReader { geometry in
                Path { path in
                    var y: CGFloat = 26
                    while y < geometry.size.height {
                        path.move(to: CGPoint(x: 0, y: y))
                        path.addLine(to: CGPoint(x: geometry.size.width, y: y))
                        y += 20
                    }
                }
                .stroke(Color.blue.opacity(0.13), lineWidth: 1)
            }
            Text(register.text ?? "")
                .font(.system(size: 12, weight: .regular, design: .monospaced))
                .foregroundStyle(Color.black.opacity(0.82))
                .lineLimit(5)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var footer: some View {
        HStack {
            Spacer()
            Text("\(characterCount) characters")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Color.secondary)
            Spacer()
        }
        .frame(height: 28)
        .background(Color.white)
    }
}
