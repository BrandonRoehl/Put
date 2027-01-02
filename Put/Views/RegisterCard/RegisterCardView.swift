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
	@Environment(\.colorScheme) var colorScheme

	var metadata: RegisterCardMetadata {
		presentation.metadata
	}

	private var accessibilityLabel: String {
		guard let registerBinContext else { return metadata.accessibilityLabel }
		return "\(metadata.accessibilityLabel), \(registerBinContext.name)"
	}

	private var cardShape: RoundedRectangle {
		RoundedRectangle(cornerRadius: 14, style: .continuous)
	}

	var headerTint: SourceAppTint {
		presentation.sourceAppTint
	}

	var sourceAppIcon: NSImage {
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
		.animation(
			reduceMotion ? nil : .easeOut(duration: 0.12),
			value: isHovered
		)
		.onHover { isHovered = $0 }
		.onTapGesture {
			let flags =
				NSApp.currentEvent?.modifierFlags ?? NSEvent.modifierFlags
			onTap(RegisterCardTapAction.action(for: flags))
		}
		.simultaneousGesture(
			TapGesture(count: 2).onEnded {
				let flags =
					NSApp.currentEvent?.modifierFlags ?? NSEvent.modifierFlags
				guard !flags.contains(.command), !flags.contains(.shift),
					!metadata.hasMissingReference
				else { return }
				onTap(.commit)
			}
		)
		.accessibilityElement(children: .combine)
		.accessibilityAddTraits(
			isSelected ? [.isButton, .isSelected] : .isButton
		)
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
