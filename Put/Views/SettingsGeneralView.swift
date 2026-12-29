import SwiftUI

/// General tab covering startup, integration, files, sound, menu bar, history, and privacy.
struct SettingsGeneralView: View {
    let model: GeneralSettingsModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                startupSection
                integrationSection
                filesSection
                otherSection
                SettingsHistorySectionView(model: model)
                SettingsPrivacySectionView(model: model)
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .onAppear {
            model.refreshDirectPasteStatus()
        }
    }

    private var startupSection: some View {
        SettingsSection("Startup") {
            Toggle(
                "Launch Put on system startup",
                isOn: Binding(
                    get: { model.launchAtLoginEnabled },
                    set: { model.setLaunchAtLoginEnabled($0) }
                )
            )
            .toggleStyle(.checkbox)
        }
    }

    private var integrationSection: some View {
        SettingsSection("Integration") {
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
                .font(.system(size: 11))
                .foregroundStyle(
                    model.directPaste.isSupported ? Color.secondary : Color.secondary.opacity(0.5)
                )
        }
    }

    private func accessibilityStatusRow(_ text: String) -> some View {
        HStack(spacing: 8) {
            Text(text)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            if let title = model.directPaste.openSystemSettingsButtonTitle {
                Button(title) {
                    model.openAccessibilitySystemSettings()
                }
                .controlSize(.small)
            }
        }
    }

    private var filesSection: some View {
        SettingsSection("Files & Images") {
            HStack {
                Text("File and image storage")
                Spacer()
                Picker(
                    "File and image storage",
                    selection: Binding(
                        get: { model.fileStorageMode },
                        set: { model.setFileStorageMode($0) }
                    )
                ) {
                    ForEach([FileStorageMode.reference, FileStorageMode.storeCopies], id: \.self) {
                        mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .frame(width: 210)
            }
            SettingsCaption("Applies to future captures only.")
        }
    }

    private var otherSection: some View {
        SettingsSection("Other") {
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
    }
}
