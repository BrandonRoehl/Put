import SwiftUI

/// Fixed-size static skeleton shown while a visible Register loads off-main.
struct RegisterCardPlaceholderView: View {
	@Environment(\.colorScheme) private var colorScheme

	private var cardShape: RoundedRectangle {
		RoundedRectangle(cornerRadius: 14, style: .continuous)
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
		.accessibilityHidden(true)
	}

	private var header: some View {
		HStack(alignment: .center, spacing: 8) {
			VStack(alignment: .leading, spacing: 6) {
				bar(width: 88, height: 12)
				bar(width: 52, height: 8)
			}
			Spacer(minLength: 0)
			Image(nsImage: SourceAppIconResolver.fallbackIcon())
				.resizable()
				.interpolation(.high)
				.frame(width: 44, height: 44)
		}
		.padding(.horizontal, 12)
		.padding(.vertical, 9)
		.frame(maxWidth: .infinity, minHeight: 62, alignment: .center)
		.background(SourceAppTintResolver.fallback.color(in: colorScheme))
	}

	private var preview: some View {
		GeometryReader { geometry in
			let metrics = RuledPaperMetrics(
				fontSize: PreviewTextMetrics.baseFontSize
					* SystemTextSize.shared.scale
			)
			ZStack(alignment: .topLeading) {
				Path { path in
					for y in metrics.linePositions(height: geometry.size.height)
					{
						path.move(to: CGPoint(x: 0, y: y))
						path.addLine(to: CGPoint(x: geometry.size.width, y: y))
					}
				}
				.stroke(Color.blue.opacity(0.13), lineWidth: 1)
				VStack(alignment: .leading, spacing: 0) {
					ForEach(
						0..<min(
							4,
							metrics.linePositions(height: geometry.size.height)
								.count
						),
						id: \.self
					) { index in
						bar(width: nil, height: 7)
							.frame(width: index.isMultiple(of: 3) ? 120 : 180)
							.frame(
								height: metrics.lineHeight,
								alignment: .center
							)
					}
				}
				.padding(.horizontal, 12)
				.padding(.top, PreviewTextMetrics.verticalPadding)
			}
		}
	}

	private var footer: some View {
		bar(width: 64, height: 8)
			.frame(maxWidth: .infinity)
			.frame(height: 28)
	}

	private func bar(width: CGFloat?, height: CGFloat) -> some View {
		RoundedRectangle(cornerRadius: 4, style: .continuous)
			.fill(Color.primary.opacity(0.12))
			.frame(width: width, height: height)
	}
}

#Preview("Placeholder and loaded card") {
	let register = RegisterSnapshot(
		id: UUID(),
		registerBinID: nil,
		kind: .text,
		text: "A sample Register for comparing the loading layout.",
		sourceAppBundleID: "com.apple.TextEdit",
		sourceAppName: "TextEdit"
	)
	let presentation = RegisterCardPresentationBuilder.make(
		register: register,
		missingReferences: []
	).presentation
	return VStack(spacing: 24) {
		ForEach([ColorScheme.light, .dark], id: \.self) { scheme in
			HStack(spacing: 24) {
				RegisterCardPlaceholderView()
				RegisterCardView(
					presentation: presentation,
					isSelected: false,
					isFocused: false,
					onTap: { _ in }
				)
			}
			.frame(width: OverlayLayout.registerCardWidth * 2 + 24, height: 340)
			.padding(24)
			.background(scheme == .dark ? Color.black : Color.white)
			.environment(\.colorScheme, scheme)
		}
	}
	.padding()
}
