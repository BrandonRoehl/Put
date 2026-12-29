import AppKit
import SwiftUI

/// Shortcuts tab: global hotkey recorder rows, clear buttons, and modifier pickers.
struct SettingsShortcutsView: View {
    let model: ShortcutsSettingsModel
    @State private var keyMonitor: Any?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                globalSection
                modifiersSection
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .onChange(of: model.recordingAction) { _, action in
            updateKeyMonitor(isRecording: action != nil)
        }
        .onDisappear {
            removeKeyMonitor()
            model.cancelRecording()
        }
    }

    private var globalSection: some View {
        SettingsSection(ShortcutsPresentation.globalSectionTitle) {
            ForEach(model.rows, id: \.action) { row in
                hotKeyRow(row)
            }
            if let message = model.hotKeyMessage {
                inlineMessage(message)
            }
            SettingsCaption(
                "Global shortcuts use Carbon and work without Accessibility or Input Monitoring."
            )
        }
    }

    private func hotKeyRow(_ row: ShortcutRowModel) -> some View {
        HStack(spacing: 8) {
            Text(row.title)
            Spacer(minLength: 12)
            Button {
                model.beginRecording(for: row.action)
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
                        Color.white.opacity(0.7),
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
            .accessibilityLabel("\(row.title) shortcut")
            .accessibilityValue(row.value)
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

    private var modifiersSection: some View {
        SettingsSection(ShortcutsPresentation.modifiersSectionTitle) {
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
            SettingsCaption(
                "Hold the Plain Text Mode modifier while committing to paste plain text only."
            )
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
            .font(.system(size: 11))
            .foregroundStyle(.red)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func updateKeyMonitor(isRecording: Bool) {
        removeKeyMonitor()
        guard isRecording else { return }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard model.recordingAction != nil else { return event }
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
