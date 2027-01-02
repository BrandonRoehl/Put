import SwiftUI

/// Content of the native SwiftUI Settings scene with the settings tabs.
struct SettingsSceneView: View {
	let model: SettingsSceneModel
	let settingsOpener: SettingsSceneOpener?

	init(
		model: SettingsSceneModel,
		settingsOpener: SettingsSceneOpener? = nil
	) {
		self.model = model
		self.settingsOpener = settingsOpener
	}

	@AppStorage(
		SettingsDefaults.selectedTabKey,
		store: SettingsDefaults.current
	) private var selectedTabRaw = SettingsTab.general.rawValue

	private var selectedTab: SettingsTab {
		SettingsTab.resolve(rawValue: selectedTabRaw)
	}

	private var selectedTabBinding: Binding<SettingsTab> {
		Binding(
			get: { selectedTab },
			set: { selectedTabRaw = $0.rawValue }
		)
	}

	var body: some View {
		Group {
			if let content = model.content {
				tabs(content)
			} else {
				ProgressView()
			}
		}
		.frame(
			minWidth: SettingsWindowMetrics.minWidth,
			maxWidth: .infinity,
			minHeight: SettingsWindowMetrics.rootMinHeight,
			maxHeight: .infinity
		)
		.navigationTitle(selectedTab.title)
		.background(
			SettingsWindowAttachment(
				onAttach: { settingsOpener?.attach($0) },
				onDetach: { settingsOpener?.detach($0) }
			)
		)
	}

	private func tabs(_ content: SettingsSceneContent) -> some View {
		TabView(selection: selectedTabBinding) {
			tab(.general) {
				SettingsGeneralView(
					model: content.generalModel,
					syncModel: content.syncModel
				)
			}
			tab(.shortcuts) {
				SettingsShortcutsView(model: content.shortcutsModel)
			}
			tab(.rules) {
				SettingsRulesView(model: content.rulesModel)
			}
			tab(.sync) {
				SettingsSyncView(model: content.syncModel)
			}
			tab(.mcp) {
				SettingsMCPView(
					model: content.mcpModel,
					settingsOpener: settingsOpener
				)
			}
			#if PUT_SPARKLE_SUPPORTED
				tab(.updates) {
					SettingsUpdatesView(model: content.updateController)
				}
			#endif
		}
		.onChange(of: selectedTab) { _, tab in
			if tab != .mcp {
				content.mcpModel.resetReveals()
			}
		}
		.onDisappear {
			content.mcpModel.resetReveals()
		}
	}

	private func tab<Content: View>(
		_ tab: SettingsTab,
		@ViewBuilder content: () -> Content
	) -> some View {
		content()
			.tag(tab)
			.tabItem {
				Label(tab.title, systemImage: tab.symbolName)
			}
	}
}

#if DEBUG
	#Preview("Settings") {
		SettingsSceneView(model: SettingsPreview.scene())
			.frame(width: 600, height: 600)
	}
#endif
