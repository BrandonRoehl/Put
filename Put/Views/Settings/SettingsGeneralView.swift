import SwiftUI

/// General tab covering startup, integration, files, sound, menu bar, history, and privacy.
struct SettingsGeneralView: View {
    let model: GeneralSettingsModel

    var body: some View {
        Form {
            Section("Startup") {
                Toggle(
                    "Launch Put at login",
                    isOn: Binding(
                        get: { model.launchAtLoginEnabled },
                        set: { model.setLaunchAtLoginEnabled($0) }
                    )
                )
                .toggleStyle(.checkbox)
            }
            Section {
                directPasteRow
                if let statusText = model.directPaste.accessibilityStatusText {
                    accessibilityStatusRow(statusText)
                }
                Toggle(
                    "Always paste as Plain Text",
                    isOn: Binding(
                        get: { model.alwaysPastePlainText },
                        set: { model.setAlwaysPastePlainText($0) }
                    )
                )
                .toggleStyle(.checkbox)
            } header: {
                Text("Integration")
            }
            Section {
                LabeledContent("File and image storage") {
                    Picker(
                        "File and image storage",
                        selection: Binding(
                            get: { model.fileStorageMode },
                            set: { model.setFileStorageMode($0) }
                        )
                    ) {
                        ForEach(
                            [FileStorageMode.reference, FileStorageMode.storeCopies],
                            id: \.self
                        ) { mode in
                            Text(mode.displayName).tag(mode)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .frame(width: 140)
                }
                Toggle(
                    "Paste images as files",
                    isOn: Binding(
                        get: { model.pasteImagesAsFiles },
                        set: { model.setPasteImagesAsFiles($0) }
                    )
                )
                .toggleStyle(.checkbox)
            } header: {
                Text("Files & Images")
            } footer: {
                Text(
                    "File and image storage applies to future captures only. Paste images as files includes an exported image file alongside the image data when pasting image Registers."
                )
            }
            Section("Sound & Appearance") {
                Toggle(
                    "Enable sound effects",
                    isOn: Binding(
                        get: { model.soundEffectsEnabled },
                        set: { model.setSoundEffectsEnabled($0) }
                    )
                )
                .toggleStyle(.checkbox)
                Toggle(
                    "Show Put icon in the menu bar",
                    isOn: Binding(
                        get: { model.showMenuBarIcon },
                        set: { model.setShowMenuBarIcon($0) }
                    )
                )
                .toggleStyle(.checkbox)
            }
            SettingsHistorySectionView(model: model)
            SettingsPrivacySectionView(model: model)
        }
        .formStyle(.grouped)
        .onAppear {
            model.refreshDirectPasteStatus()
        }
    }

    private var directPasteRow: some View {
        VStack(alignment: .leading, spacing: 3) {
            Toggle(
                DirectPasteSettings.title,
                isOn: Binding(
                    get: { model.directPaste.isEnabled },
                    set: { model.setDirectPasteEnabled($0) }
                )
            )
            .toggleStyle(.checkbox)
            .disabled(model.directPaste.isRowDisabled)
            Text(DirectPasteSettings.subtitle)
                .font(.caption)
                .foregroundStyle(
                    model.directPaste.isSupported ? Color.secondary : Color.secondary.opacity(0.5)
                )
        }
    }

    private func accessibilityStatusRow(_ text: String) -> some View {
        HStack(spacing: 8) {
            Text(text)
                .font(.caption)
                .foregroundStyle(.secondary)
            if let title = model.directPaste.openSystemSettingsButtonTitle {
                Button(title) {
                    model.openAccessibilitySystemSettings()
                }
                .controlSize(.small)
            }
        }
    }
}

#if DEBUG
#Preview("General") {
    SettingsGeneralView(model: SettingsPreview.general())
        .frame(width: 600, height: 600)
}
#endif
