import AppKit
import SwiftUI

/// Shortcuts tab: global hotkey recorder rows, clear buttons, and modifier pickers.
struct SettingsShortcutsView: View {
    let model: ShortcutsSettingsModel
    @State private var keyMonitor: Any?
    @State private var hostWindowNumber: Int?
    @FocusState private var recordingFocus: HotKeyAction?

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
                Text("Global shortcuts work without Accessibility or Input Monitoring permission.")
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
                        .font(.system(size: 12, weight: .medium, design: .monospaced))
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
                Text("Hold the Plain Text Mode modifier while committing to paste plain text only.")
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
            NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)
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

    private func hotKeyRow(_ row: ShortcutRowModel) -> some View {
        HStack(spacing: 8) {
            Text(row.title)
            Spacer(minLength: 12)
            Button {
                model.beginRecording(for: row.action)
                recordingFocus = row.action
            } label: {
                Text(row.value)
                    .font(.system(size: 12, weight: row.isRecording ? .semibold : .regular))
                    .foregroundStyle(
                        row.isRecording
                            ? Color.accentColor
                            : (row.isBound ? Color.primary : Color.secondary)
                    )
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(minWidth: 116)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(
                        Color.primary.opacity(0.06),
                        in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                    )
                    .overlay {
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .strokeBorder(
                                row.isRecording
                                    ? Color.accentColor : Color.primary.opacity(0.12),
                                lineWidth: row.isRecording ? 1.5 : 1
                            )
                    }
            }
            .buttonStyle(.plain)
            .focusable()
            .focused($recordingFocus, equals: row.action)
            .accessibilityLabel("\(row.title) shortcut")
            .accessibilityValue(row.value)
            Button(ShortcutsPresentation.restoreDefaultButtonTitle) {
                model.restoreDefaultBinding(for: row.action)
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .frame(width: 22, height: 22)
            .disabled(!row.canRestoreDefault)
            .accessibilityLabel("Restore default \(row.title)")
            Button(ShortcutsPresentation.clearButtonTitle) {
                model.clearBinding(for: row.action)
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .frame(width: 22, height: 22)
            .disabled(!row.isBound)
            .accessibilityLabel("Clear \(row.title)")
        }
    }

    private func modifierPicker(
        label: String,
        selection: PlainTextModifier,
        set: @escaping (PlainTextModifier) -> Void
    ) -> some View {
        Picker(
            label,
            selection: Binding(get: { selection }, set: set)
        ) {
            ForEach(model.modifierOptions, id: \.self) { option in
                Text(option.pickerLabel).tag(option)
            }
        }
        .labelsHidden()
        .pickerStyle(.menu)
        .frame(width: 146)
        .accessibilityLabel("\(label) modifier")
    }

    private func inlineMessage(_ message: String) -> some View {
        Text(message)
            .font(.caption)
            .foregroundStyle(.red)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func applyFocusDecision(
        _ decision: ShortcutRecordingState.FocusDecision
    ) {
        switch decision {
        case .none:
            break
        case .clearFocus:
            recordingFocus = nil
            updateKeyMonitor(isRecording: false)
        case .startMonitoring:
            updateKeyMonitor(isRecording: true)
        case .stopMonitoring:
            updateKeyMonitor(isRecording: false)
        case .cancelRecording:
            model.cancelRecording()
            updateKeyMonitor(isRecording: false)
        }
    }

    private func updateKeyMonitor(isRecording: Bool) {
        removeKeyMonitor()
        guard isRecording else { return }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard let recordingAction = model.recordingAction,
                model.recordingState.acceptsKey(isFieldFocused: recordingFocus == recordingAction)
            else {
                return event
            }
            model.handleRecordedKey(keyCode: event.keyCode, modifierFlags: event.modifierFlags)
            return nil
        }
    }

    private func removeKeyMonitor() {
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
            self.keyMonitor = nil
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
