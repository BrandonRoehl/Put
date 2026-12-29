import SwiftUI

/// Content of the native SwiftUI Settings scene with the four settings tabs.
struct SettingsSceneView: View {
    let model: SettingsSceneModel

    private enum Layout {
        static let minWidth: CGFloat = 560
        static let idealWidth: CGFloat = 660
        static let minHeight: CGFloat = 420
        static let idealHeight: CGFloat = 500
    }

    var body: some View {
        if let content = model.content {
            TabView {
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
            }
            .frame(
                minWidth: Layout.minWidth,
                idealWidth: Layout.idealWidth,
                minHeight: Layout.minHeight,
                idealHeight: Layout.idealHeight
            )
        } else {
            ProgressView()
                .frame(
                    minWidth: Layout.minWidth,
                    idealWidth: Layout.idealWidth,
                    minHeight: Layout.minHeight,
                    idealHeight: Layout.idealHeight
                )
        }
    }

    private func tab<Content: View>(
        _ tab: SettingsTab,
        @ViewBuilder content: () -> Content
    ) -> some View {
        content()
            .tabItem {
                Label(tab.title, systemImage: tab.symbolName)
            }
    }
}
