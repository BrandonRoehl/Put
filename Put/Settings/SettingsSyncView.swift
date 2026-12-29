import SwiftUI

/// Sync tab: active Enable iCloud Sync toggle, truthful status, and help caption.
struct SettingsSyncView: View {
    let model: SyncSettingsModel

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SettingsSection("iCloud Sync") {
                Toggle(
                    SyncSettingsPresentation.title,
                    isOn: Binding(
                        get: { model.isEnabled },
                        set: { enabled in
                            Task { await model.setEnabled(enabled) }
                        }
                    )
                )
                .toggleStyle(.checkbox)
                .disabled(model.isBusy)
                HStack {
                    Text(SyncSettingsPresentation.statusTitle)
                    Spacer()
                    Text(model.status.label)
                        .foregroundStyle(model.status.isError ? Color.red : Color.secondary)
                }
                SettingsCaption(SyncSettingsPresentation.caption)
            }
            Spacer()
        }
        .padding(22)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .task {
            await model.restoreIfNeeded()
            await model.refresh()
        }
    }
}

/// Placeholder content for tabs whose configuration arrives in later tickets.
struct SettingsPlaceholderView: View {
    let title: String
    let message: String

    var body: some View {
        VStack(spacing: 6) {
            Text(title)
                .font(.system(size: 14, weight: .semibold))
            Text(message)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
