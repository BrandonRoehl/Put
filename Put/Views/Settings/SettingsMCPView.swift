import AppKit
import SwiftUI

/// MCP tab: opt-in loopback server settings, local auth, status, and sample config.
struct SettingsMCPView: View {
    let model: MCPSettingsModel
    @State private var portText = ""
    @FocusState private var portFieldFocused: Bool

    var body: some View {
        Form {
            Section {
                Toggle(
                    MCPPresentation.enableTitle,
                    isOn: Binding(
                        get: { model.isEnabled },
                        set: { enabled in
                            Task { await model.setEnabled(enabled) }
                        }
                    )
                )
                .toggleStyle(.checkbox)
                LabeledContent(MCPPresentation.statusTitle) {
                    Text(model.status.label)
                        .foregroundStyle(model.status.isError ? Color.red : Color.secondary)
                }
                LabeledContent(MCPPresentation.portTitle) {
                    HStack(spacing: 4) {
                        TextField("", text: $portText)
                            .labelsHidden()
                            .frame(width: 68)
                            .multilineTextAlignment(.trailing)
                            .focused($portFieldFocused)
                            .onSubmit { applyPort() }
                        Stepper(
                            "",
                            onIncrement: { adjustPort(by: 1) },
                            onDecrement: { adjustPort(by: -1) }
                        )
                        .labelsHidden()
                    }
                }
                if let message = model.portErrorMessage {
                    errorText(message)
                }
                if let message = model.serverErrorMessage {
                    errorText(message)
                }
            } header: {
                Text(MCPPresentation.sectionTitle)
            } footer: {
                Text(MCPPresentation.serverCaption)
            }

            Section {
                LabeledContent(MCPPresentation.endpointTitle) {
                    HStack(spacing: 8) {
                        Text(model.endpoint)
                            .font(.caption.monospaced())
                            .textSelection(.enabled)
                            .lineLimit(1)
                        copyButton(title: MCPPresentation.copyTitle, value: model.endpoint)
                    }
                }
                LabeledContent(MCPPresentation.tokenTitle) {
                    HStack(spacing: 8) {
                        Text(
                            model.token.isEmpty
                                ? MCPPresentation.tokenPlaceholder
                                : model.token
                        )
                        .font(.caption.monospaced())
                        .textSelection(.enabled)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        copyButton(
                            title: MCPPresentation.copyTitle,
                            value: model.token,
                            disabled: model.token.isEmpty
                        )
                    }
                }
                Button(MCPPresentation.regenerateTokenTitle) {
                    model.regenerateToken()
                }
                .controlSize(.small)
            } header: {
                Text("Connection")
            }

            Section {
                Text(model.sampleClientConfiguration)
                    .font(.caption.monospaced())
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                Button(MCPPresentation.copyConfigurationTitle) {
                    copy(model.sampleClientConfiguration)
                }
                .controlSize(.small)
            } header: {
                Text(MCPPresentation.sampleSectionTitle)
            }

            Section("Tools & Privacy") {
                Text(MCPPresentation.toolsCaption)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .formStyle(.grouped)
        .onAppear {
            portText = String(model.port)
        }
        .onChange(of: model.port) { _, newPort in
            portText = String(newPort)
        }
        .onChange(of: portFieldFocused) { _, focused in
            if !focused {
                applyPort()
            }
        }
        .task {
            await model.restoreIfNeeded()
        }
    }

    private func applyPort() {
        let submitted = portText
        Task {
            _ = await model.applyPortText(submitted)
            portText = String(model.port)
        }
    }

    private func adjustPort(by delta: Int) {
        let target = model.port + delta
        Task {
            _ = await model.setPort(target)
            portText = String(model.port)
        }
    }

    private func errorText(_ message: String) -> some View {
        Text(message)
            .font(.caption)
            .foregroundStyle(Color.red)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func copyButton(
        title: String,
        value: String,
        disabled: Bool = false
    ) -> some View {
        Button(title) {
            copy(value)
        }
        .controlSize(.small)
        .disabled(disabled || value.isEmpty)
    }

    private func copy(_ value: String) {
        guard !value.isEmpty else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(value, forType: .string)
    }
}

#if DEBUG
#Preview("MCP") {
    SettingsMCPView(model: SettingsPreview.mcp())
        .frame(width: 600, height: 600)
}
#endif
