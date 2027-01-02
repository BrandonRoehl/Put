import AppKit
import SwiftUI

/// Shortcuts tab: global hotkey recorder rows, clear buttons, and modifier pickers.
struct SettingsShortcutsView: View {
	let model: ShortcutsSettingsModel
	@State var keyMonitor: Any?
	@State private var hostWindowNumber: Int?
	@FocusState var recordingFocus: HotKeyAction?

	var body: some View {
		Form {
			Section {
				ForEach(model.rows, id: \.action) { row in
					hotKeyRow(row)
				}
				Button(ShortcutsPresentation.restoreDefaultsButtonTitle) {
					model.restoreDefaultBindings()
				}
				.disabled(!model.canRestoreDefaultBindings)
				if let message = model.hotKeyMessage {
					inlineMessage(message)
				}
			} header: {
				Text(ShortcutsPresentation.globalSectionTitle)
			} footer: {
				Text(
					"Global shortcuts work without Accessibility or Input Monitoring permission."
				)
			}
			Section {
				HStack(spacing: 8) {
					Text(ShortcutsPresentation.quickPasteSectionTitle)
					Spacer(minLength: 12)
					modifierPicker(
						label: ShortcutsPresentation.quickPasteSectionTitle,
						selection: model.quickPasteModifier,
						set: { model.setQuickPasteModifier($0) }
					)
					Text(ShortcutsPresentation.quickPasteDigits)
						.font(
							.system(
								size: 12,
								weight: .medium,
								design: .monospaced
							)
						)
						.foregroundStyle(.secondary)
						.frame(width: 32, alignment: .leading)
				}
				HStack(spacing: 8) {
					Text(ShortcutsPresentation.plainTextSectionTitle)
					Spacer(minLength: 12)
					modifierPicker(
						label: ShortcutsPresentation.plainTextSectionTitle,
						selection: model.plainTextModifier,
						set: { model.setPlainTextModifier($0) }
					)
					Text("")
						.frame(width: 32)
				}
				if let message = model.modifierMessage {
					inlineMessage(message)
				}
			} header: {
				Text(ShortcutsPresentation.modifiersSectionTitle)
			} footer: {
				Text(
					"Hold the Plain Text Mode modifier while committing to paste plain text only."
				)
			}
		}
		.formStyle(.grouped)
		.background(WindowNumberReader { hostWindowNumber = $0 })
		.onChange(of: model.recordingAction) { _, _ in
			applyFocusDecision(
				model.recordingState.decision(
					for: .recordingActionChanged,
					focusedRow: recordingFocus
				)
			)
		}
		.onChange(of: recordingFocus) { _, focused in
			applyFocusDecision(
				model.recordingState.decision(
					for: .recordingFocusChanged,
					focusedRow: focused
				)
			)
		}
		.onReceive(
			NotificationCenter.default.publisher(
				for: NSWindow.didResignKeyNotification
			)
		) { notification in
			guard let window = notification.object as? NSWindow,
				window.windowNumber == hostWindowNumber
			else {
				return
			}
			if model.recordingAction != nil {
				model.cancelRecording()
			}
		}
		.onDisappear {
			removeKeyMonitor()
			model.cancelRecording()
		}
	}
}

private struct WindowNumberReader: NSViewRepresentable {
	let onWindowNumber: (Int?) -> Void

	func makeNSView(context: Context) -> WindowNumberReportingView {
		let view = WindowNumberReportingView()
		view.onWindowNumber = onWindowNumber
		return view
	}

	func updateNSView(_ nsView: WindowNumberReportingView, context: Context) {
		nsView.onWindowNumber = onWindowNumber
	}
}

private final class WindowNumberReportingView: NSView {
	var onWindowNumber: ((Int?) -> Void)?

	override func viewDidMoveToWindow() {
		super.viewDidMoveToWindow()
		onWindowNumber?(window?.windowNumber)
	}
}

#if DEBUG
	#Preview("Shortcuts") {
		SettingsShortcutsView(model: SettingsPreview.shortcuts())
			.frame(width: 600, height: 600)
	}
#endif
