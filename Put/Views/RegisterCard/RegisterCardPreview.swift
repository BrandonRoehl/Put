import SwiftUI

/// Body templates for the five Register kinds and mixed previews.
struct RegisterCardPreview: View {
    let presentation: RegisterCardPresentation
    var onLocate: ((Int) -> Void)?

    var metadata: RegisterCardMetadata {
        presentation.metadata
    }

    @ViewBuilder var body: some View {
        switch metadata.template {
        case .ruledPaper:
            ruledPaperPreview
        case .richText:
            richTextPreview
        case .link:
            linkPreview
        case .image:
            imagePreview
        case .files:
            filesPreview
        case .mixed:
            mixedPreview
        }
    }

    private var ruledPaperPreview: some View {
        ZStack(alignment: .topLeading) {
            CardPalette.ruledPaper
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
            Text(presentation.plainPreviewText)
                .font(.system(size: 12, weight: .regular, design: .monospaced))
                .foregroundStyle(Color.primary.opacity(0.82))
                .lineLimit(5)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var richTextPreview: some View {
        cleanBody {
            Text(presentation.richText ?? AttributedString(presentation.plainPreviewText))
                .font(.system(size: 12))
                .foregroundStyle(Color.primary.opacity(0.84))
                .lineLimit(5)
                .multilineTextAlignment(.leading)
        }
    }

    private var linkPreview: some View {
        let text: String
        if case .link(let linkText) = metadata.items.first {
            text = linkText
        } else {
            text = presentation.plainPreviewText
        }
        return cleanBody {
            Text(text)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Color.primary.opacity(0.84))
                .lineLimit(5)
                .multilineTextAlignment(.leading)
                .textSelection(.disabled)
        }
    }

    private var imagePreview: some View {
        GeometryReader { geometry in
            ZStack {
                CardPalette.imageBackground
                if let image = presentation.image {
                    Image(decorative: image.cgImage, scale: 1)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFill()
                        .frame(width: geometry.size.width, height: geometry.size.height)
                        .clipped()
                } else {
                    Image(systemName: "photo")
                        .font(.system(size: 28))
                        .foregroundStyle(Color.secondary.opacity(0.65))
                }
            }
        }
    }

    private func cleanBody<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(CardPalette.surface)
    }
}
