import AppKit
import SwiftUI

/// MCP tab: opt-in loopback server settings, local auth, status, and sample config.
struct SettingsMCPView: View {
	let model: MCPSettingsModel
	@State var portText = ""
	@FocusState var portFieldFocused: Bool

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
						.foregroundStyle(
							model.status.isError ? Color.red : Color.secondary
						)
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
						Button(MCPPresentation.copyEndpointTitle) {
							model.copyEndpoint()
						}
						.controlSize(.small)
					}
				}
				LabeledContent(MCPPresentation.tokenTitle) {
					HStack(spacing: 8) {
						Text(tokenDisplayValue)
							.font(.caption.monospaced())
							.textSelection(.enabled)
							.lineLimit(1)
							.truncationMode(.middle)
						Button(
							model.isTokenRevealed
								? MCPPresentation.hideTokenTitle
								: MCPPresentation.revealTokenTitle
						) {
							model.isTokenRevealed.toggle()
						}
						.controlSize(.small)
						.disabled(model.token.isEmpty)
						Button(MCPPresentation.copyTokenTitle) {
							model.copyToken()
						}
						.controlSize(.small)
						.disabled(model.token.isEmpty)
					}
				}
				if let message = model.tokenErrorMessage {
					errorText(message)
					if model.token.isEmpty {
						Button(MCPPresentation.retryTitle) {
							Task { await model.retryTokenCreation() }
						}
						.controlSize(.small)
					}
				}
				Button(MCPPresentation.regenerateTokenTitle) {
					model.regenerateToken()
				}
				.controlSize(.small)
				.disabled(model.isEnabled && model.token.isEmpty)
			} header: {
				Text("Connection")
			}

			Section {
				Text(sampleDisplayValue)
					.font(.caption.monospaced())
					.textSelection(.enabled)
					.fixedSize(horizontal: false, vertical: true)
				HStack(spacing: 8) {
					Button(
						model.isSampleConfigurationRevealed
							? MCPPresentation.hideConfigurationTitle
							: MCPPresentation.revealConfigurationTitle
					) {
						model.isSampleConfigurationRevealed.toggle()
					}
					.controlSize(.small)
					.disabled(model.token.isEmpty)
					Button(MCPPresentation.copyConfigurationTitle) {
						model.copyClientConfiguration()
					}
					.controlSize(.small)
					.disabled(model.token.isEmpty)
				}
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
		.onReceive(
			NotificationCenter.default.publisher(
				for: NSWindow.willCloseNotification
			)
		) { notification in
			guard let window = notification.object as? NSWindow,
				window.identifier
					== SettingsSceneOpener.swiftUISettingsSceneWindowIdentifier
			else {
				return
			}
			model.resetReveals()
		}
		.onDisappear {
			model.resetReveals()
		}
	}

}

#if DEBUG
	#Preview("MCP") {
		SettingsMCPView(model: SettingsPreview.mcp())
			.frame(width: 600, height: 600)
	}
#endif
