import AppKit
import SwiftUI

/// Content of the native SwiftUI Settings scene with the settings tabs.
struct SettingsSceneView: View {
    let model: SettingsSceneModel
    @AppStorage("SettingsSelectedTab") private var selectedTabRaw = SettingsTab.general.rawValue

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
        if let content = model.content {
            TabView(selection: selectedTabBinding) {
                tab(.general) {
                    SettingsGeneralView(model: content.generalModel)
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
                    SettingsMCPView(model: content.mcpModel)
                }
                #if PUT_SPARKLE_SUPPORTED
                    tab(.updates) {
                        SettingsUpdatesView(model: content.updateController)
                    }
                #endif
            }
            .frame(
                minWidth: SettingsWindowMetrics.minWidth,
                maxWidth: .infinity,
                minHeight: SettingsWindowMetrics.minHeight,
                maxHeight: .infinity
            )
            .navigationTitle(selectedTab.title)
            .background(SettingsWindowConfigurator())
        } else {
            ProgressView()
                .frame(
                    minWidth: SettingsWindowMetrics.minWidth,
                    maxWidth: .infinity,
                    minHeight: SettingsWindowMetrics.minHeight,
                    maxHeight: .infinity
                )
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

private enum SettingsWindowMetrics {
    static let minWidth: CGFloat = 520
    static let initialWidth: CGFloat = 600
    static let minHeight: CGFloat = 420
    static let initialHeight: CGFloat = 600
    static let minSize = NSSize(width: minWidth, height: minHeight)
    static let initialSize = NSSize(width: initialWidth, height: initialHeight)
    static let initialWidthAppliedKey = "PutSettingsRefreshInitialSizeApplied"
}

/// Makes SwiftUI's standard Settings window resizable and sets a comfortable initial size.
private struct SettingsWindowConfigurator: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        SettingsWindowConfiguratorView()
    }

    func updateNSView(_ nsView: NSView, context: Context) {}
}

private final class SettingsWindowConfiguratorView: NSView {
    private var styleMaskObservation: NSKeyValueObservation?
    private weak var configuredWindow: NSWindow?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard let window else {
            styleMaskObservation = nil
            configuredWindow = nil
            return
        }
        guard configuredWindow !== window else { return }
        configuredWindow = window

        window.contentMinSize = SettingsWindowMetrics.minSize
        if !UserDefaults.standard.bool(
            forKey: SettingsWindowMetrics.initialWidthAppliedKey
        ) {
            window.setContentSize(SettingsWindowMetrics.initialSize)
            UserDefaults.standard.set(
                true,
                forKey: SettingsWindowMetrics.initialWidthAppliedKey
            )
        }
        ensureResizable(window)

        styleMaskObservation = window.observe(\.styleMask, options: [.new]) {
            [weak self, weak window] _, _ in
            Task { @MainActor [weak self, weak window] in
                guard let self, let window else { return }
                self.ensureResizable(window)
            }
        }
    }

    private func ensureResizable(_ window: NSWindow) {
        guard !window.styleMask.contains(.resizable) else { return }
        window.styleMask.insert(.resizable)
        window.contentMinSize = SettingsWindowMetrics.minSize
    }
}

#if DEBUG
#Preview("Settings") {
    SettingsSceneView(model: SettingsPreview.scene())
        .frame(width: 600, height: 600)
}
#endif
