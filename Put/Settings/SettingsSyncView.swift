import SwiftUI

/// Sync tab for the local-only slice; the toggle is greyed out, disabled, and unwired.
struct SettingsSyncView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle(
                SyncSettingsPresentation.title,
                isOn: .constant(SyncSettingsPresentation.isEnabled)
            )
            .toggleStyle(.checkbox)
            .disabled(!SyncSettingsPresentation.isToggleEnabled)
            Text(SyncSettingsPresentation.unavailableCaption)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            Spacer()
        }
        .padding(22)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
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
