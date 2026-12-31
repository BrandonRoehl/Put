#if PUT_SPARKLE_SUPPORTED
import SwiftUI

/// Updates tab showing installed identity, truthful status, shared update action and Sparkle preferences.
struct SettingsUpdatesView: View {
    let model: UpdateController

    var body: some View {
        Form {
            Section("Installed Version") {
                LabeledContent("Version") {
                    Text(model.installedVersion.displayVersion)
                }
                LabeledContent("Build") {
                    Text(model.installedVersion.buildVersion)
                }
                LabeledContent("Status") {
                    Text(model.statusText)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.trailing)
                }
                LabeledContent("Last checked") {
                    Text(model.lastCheckText)
                        .foregroundStyle(.secondary)
                }
            }

            Section("Update") {
                if let reason = model.unavailableReason {
                    Text(reason)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Button(model.menuTitle) {
                    model.checkForUpdates()
                }
                .disabled(!model.canPerformPrimaryAction)
                Link("View Release History", destination: UpdatePresentation.releaseHistoryURL)
            }

            Section {
                Toggle(
                    "Automatically check for updates",
                    isOn: Binding(
                        get: { model.automaticallyChecksForUpdates },
                        set: { model.setAutomaticallyChecksForUpdates($0) }
                    )
                )
                .toggleStyle(.checkbox)

                LabeledContent("Check frequency") {
                    Picker(
                        "Check frequency",
                        selection: Binding(
                            get: { model.updateCheckInterval },
                            set: { model.setUpdateCheckInterval($0) }
                        )
                    ) {
                        ForEach(UpdateCheckFrequency.allCases, id: \.self) { frequency in
                            Text(frequency.title).tag(frequency.seconds)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .frame(width: 140)
                }
                .disabled(!model.automaticallyChecksForUpdates)

                Toggle(
                    "Automatically download and install updates",
                    isOn: Binding(
                        get: { model.effectiveAutomaticallyDownloadsUpdates },
                        set: { model.setAutomaticallyDownloadsUpdates($0) }
                    )
                )
                .toggleStyle(.checkbox)
                .disabled(
                    !model.automaticallyChecksForUpdates || !model.allowsAutomaticUpdates
                )
            } header: {
                Text("Automatic Updates")
            } footer: {
                Text(automaticUpdatesFooter)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                Toggle(
                    UpdateNotificationPresentation.remindersTitle,
                    isOn: Binding(
                        get: { model.updateRemindersEnabled },
                        set: { model.setUpdateRemindersEnabled($0) }
                    )
                )
                .toggleStyle(.checkbox)
                .disabled(!model.isAvailable || !model.automaticallyChecksForUpdates)

                if model.notificationAuthorization == .denied {
                    LabeledContent(
                        UpdateNotificationPresentation.notificationsDisabledMessage
                    ) {
                        Button(UpdateNotificationPresentation.openNotificationSettingsTitle) {
                            model.openNotificationSettings()
                        }
                    }
                }
            } header: {
                Text("Notifications")
            } footer: {
                Text(
                    "Put sends one local notification per new update found by scheduled checks. Declining notifications never removes update actions from the menu or this tab."
                )
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .onAppear {
            model.refresh()
        }
    }

    private var automaticUpdatesFooter: String {
        if !model.automaticallyChecksForUpdates {
            if model.offer != nil {
                return
                    "Automatic checking is off. An update Sparkle already staged is still available from the update action above."
            }
            return "Automatic checking is off. Manual checks remain available above."
        }
        return
            "When enabled, Put downloads updates in the background and installs them the next time it quits normally. Put never forces you to quit."
    }
}

#if DEBUG
    #Preview("Updates") {
        SettingsUpdatesView(
            model: UpdateController(unavailableReason: UpdateStartupResolver.developmentInactiveReason)
        )
        .frame(width: 600, height: 600)
    }
#endif
#endif
