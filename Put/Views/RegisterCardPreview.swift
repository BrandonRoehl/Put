import AppKit
import SwiftUI

/// Body templates for the five Register kinds and mixed previews.
struct RegisterCardPreview: View {
    let register: RegisterSnapshot
    let metadata: RegisterCardMetadata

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
            Text(plainPreviewText)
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

    private var richTextPreview: some View {
        let preview = firstPreviewItem
        let data: Data?
        let fallback: String
        if case .richText(let richData, let plainText) = preview {
            data = richData
            fallback = plainText
        } else {
            data = nil
            fallback = plainPreviewText
        }
        return cleanBody {
            Text(RegisterCardAttributedText.make(data: data, plainText: fallback))
                .font(.system(size: 12))
                .foregroundStyle(Color.black.opacity(0.84))
                .lineLimit(5)
                .multilineTextAlignment(.leading)
        }
    }

    private var linkPreview: some View {
        let preview = firstPreviewItem
        let text: String
        if case .link(let linkText) = preview {
            text = linkText
        } else {
            text = plainPreviewText
        }
        return cleanBody {
            Text(text)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Color.black.opacity(0.84))
                .lineLimit(5)
                .multilineTextAlignment(.leading)
                .textSelection(.disabled)
        }
    }

    private var imagePreview: some View {
        let preview = firstPreviewItem
        var data: Data?
        if case .image(let imageData) = preview {
            data = imageData
        }
        return ZStack {
            Color(red: 0.97, green: 0.97, blue: 0.975)
            if let data, let image = NSImage(data: data) {
                Image(nsImage: image)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFill()
                    .clipped()
            } else {
                Image(systemName: "photo")
                    .font(.system(size: 28))
                    .foregroundStyle(Color.secondary.opacity(0.65))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var filesPreview: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(metadata.items.prefix(5).enumerated()), id: \.offset) { _, item in
                    if case .file(let name, let isZip) = item {
                        HStack(spacing: 6) {
                            Image(systemName: isZip ? "zipper.page" : "text.rectangle.page")
                                .font(.system(size: 12, weight: .medium))
                            Text(name)
                                .font(.system(size: 11, weight: .medium))
                                .lineLimit(1)
                        }
                        .foregroundStyle(Color.black.opacity(0.78))
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(10)
        }
        .background(Color.white)
    }

    private var mixedPreview: some View {
        ZStack(alignment: .topLeading) {
            Color(red: 0.95, green: 0.955, blue: 0.97)
            ForEach(Array(metadata.items.prefix(2).enumerated()), id: \.offset) {
                index, item in
                RegisterCardCompactPreview(item: item)
                    .padding(9)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .background(Color.white)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .shadow(color: .black.opacity(0.08), radius: 2, y: 1)
                    .padding(.top, CGFloat(index) * 14)
                    .padding(.leading, CGFloat(index) * 12)
                    .padding(.trailing, CGFloat(index) * 4)
                    .padding(.bottom, CGFloat(index) * 4)
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func cleanBody<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(Color.white)
    }

    private var firstPreviewItem: RegisterCardPreviewItem? {
        metadata.items.first
    }

    private var plainPreviewText: String {
        guard let first = metadata.items.first else { return register.text ?? "" }
        switch first {
        case .text(let text): return text
        case .richText(_, let plainText): return plainText
        case .link(let text): return text
        case .image, .file: return register.text ?? ""
        }
    }
}
