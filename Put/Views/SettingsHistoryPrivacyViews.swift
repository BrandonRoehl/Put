import SwiftUI

/// History capacity slider, snap labels, and destructive clear action with confirmation.
struct SettingsHistorySectionView: View {
    let model: GeneralSettingsModel
    @State private var showsClearConfirmation = false

    var body: some View {
        SettingsSection("History capacity") {
            HStack {
                Text("Clipboard History limit")
                Spacer()
                Text(HistoryCapacity.label(for: model.historyCapacity))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            Slider(
                value: Binding(
                    get: { Double(model.historyCapacityIndex) },
                    set: { model.setHistoryCapacityIndex(Int($0.rounded())) }
                ),
                in: 0...Double(HistoryCapacity.allowedCounts.count - 1),
                step: 1
            )
            .accessibilityLabel("History capacity")
            .accessibilityValue(HistoryCapacity.label(for: model.historyCapacity))
            capacityLabels
            SettingsCaption("Applies to Clipboard History only.")
            Button(ClearClipboardHistoryCopy.buttonTitle) {
                showsClearConfirmation = true
            }
            .controlSize(.small)
        }
        .alert(ClearClipboardHistoryCopy.title, isPresented: $showsClearConfirmation) {
            Button(ClearClipboardHistoryCopy.confirmTitle, role: .destructive) {
                model.clearClipboardHistory()
            }
            Button(ClearClipboardHistoryCopy.cancelTitle, role: .cancel) {}
        } message: {
            Text(ClearClipboardHistoryCopy.message)
        }
    }

    private var capacityLabels: some View {
        HStack(spacing: 0) {
            ForEach(Array(HistoryCapacity.allowedCounts.enumerated()), id: \.element) {
                index, count in
                Text(HistoryCapacity.label(for: count))
                    .font(
                        .system(
                            size: 10,
                            weight: index == model.historyCapacityIndex ? .semibold : .regular
                        )
                    )
                    .foregroundStyle(
                        index == model.historyCapacityIndex ? Color.primary : Color.secondary
                    )
                    .frame(maxWidth: .infinity, alignment: alignment(for: index))
            }
        }
    }

    private func alignment(for index: Int) -> Alignment {
        if index == 0 { return .leading }
        if index == HistoryCapacity.allowedCounts.count - 1 { return .trailing }
        return .center
    }
}

/// Reactive pasteboard privacy status and System Settings shortcut when restricted.
struct SettingsPrivacySectionView: View {
    let model: GeneralSettingsModel

    var body: some View {
        SettingsSection("Privacy") {
            HStack {
                Text(PasteboardAccessSettings.title)
                Spacer()
                Text(model.pasteboardAccessSettings.statusLabel)
                    .foregroundStyle(.secondary)
            }
            if let title = model.pasteboardAccessSettings.openSystemSettingsButtonTitle {
                Button(title) {
                    model.openPasteboardSystemSettings()
                }
                .controlSize(.small)
            }
            SettingsCaption(
                "Explicit commits remain available while background capture is paused."
            )
        }
    }
}
