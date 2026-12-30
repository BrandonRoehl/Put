import SwiftUI

/// Sync tab: active Enable iCloud Sync toggle, truthful status, and help caption.
struct SettingsSyncView: View {
    let model: SyncSettingsModel

    var body: some View {
        Form {
            Section {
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
                LabeledContent(SyncSettingsPresentation.statusTitle) {
                    Text(model.status.label)
                        .foregroundStyle(model.status.isError ? Color.red : Color.secondary)
                }
            } header: {
                Text(SyncSettingsPresentation.sectionTitle)
            } footer: {
                Text(SyncSettingsPresentation.caption)
            }
        }
        .formStyle(.grouped)
        .task {
            await model.restoreIfNeeded()
            await model.refresh()
        }
    }
}

#if DEBUG
#Preview("Sync") {
    SettingsSyncView(model: SettingsPreview.sync())
        .frame(width: 600, height: 600)
}
#endif
