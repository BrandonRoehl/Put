import Observation
import SwiftUI

/// Shared Settings chrome header, tab bar, footer, and help popover.
struct SettingsRootView: View {
    let generalModel: GeneralSettingsModel
    let shortcutsModel: ShortcutsSettingsModel
    let rulesModel: CaptureRulesModel
    let syncModel: SyncSettingsModel
    @Bindable var presentation: SettingsPresentationModel
    @State private var showsHelp = false

    private var selectedTab: SettingsTab { presentation.selectedTab }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            tabContent
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            footer
        }
        .frame(
            width: SettingsChrome.contentSize.width,
            height: SettingsChrome.contentSize.height
        )
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private var header: some View {
        VStack(spacing: 10) {
            Text(selectedTab.title)
                .font(.system(size: 15, weight: .semibold))
                .frame(maxWidth: .infinity, alignment: .center)
            HStack(spacing: 6) {
                ForEach(SettingsTab.allCases) { tab in
                    SettingsTabButton(tab: tab, isSelected: selectedTab == tab) {
                        presentation.selectedTab = tab
                        showsHelp = false
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .center)
        }
        .padding(.top, 14)
        .padding(.horizontal, 20)
        .padding(.bottom, 10)
    }

    @ViewBuilder
    private var tabContent: some View {
        switch selectedTab {
        case .general:
            SettingsGeneralView(model: generalModel)
        case .shortcuts:
            SettingsShortcutsView(model: shortcutsModel)
        case .rules:
            SettingsRulesView(model: rulesModel)
        case .sync:
            SettingsSyncView(model: syncModel)
        }
    }

    private var footer: some View {
        HStack {
            Spacer()
            Button {
                showsHelp.toggle()
            } label: {
                Image(systemName: "questionmark")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 24, height: 24)
                    .background(Circle().fill(Color.white.opacity(0.85)))
                    .overlay {
                        Circle()
                            .strokeBorder(Color.secondary.opacity(0.3), lineWidth: 1)
                    }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(SettingsChrome.helpButtonAccessibilityLabel)
            .popover(isPresented: $showsHelp, arrowEdge: .bottom) {
                Text(selectedTab.helpText)
                    .font(.system(size: 12))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(12)
                    .frame(width: 280, alignment: .leading)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 9)
    }
}

/// One tab in the centered icon tab bar.
private struct SettingsTabButton: View {
    let tab: SettingsTab
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: tab.symbolName)
                    .font(.system(size: 16, weight: .medium))
                Text(tab.title)
                    .font(.system(size: 11, weight: isSelected ? .semibold : .regular))
            }
            .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)
            .frame(width: 72, height: 50)
            .background(
                isSelected ? Color.white : Color.clear,
                in: RoundedRectangle(cornerRadius: 10, style: .continuous)
            )
            .overlay {
                if isSelected {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.06), lineWidth: 1)
                }
            }
            .shadow(
                color: isSelected ? Color.black.opacity(0.08) : .clear,
                radius: 3,
                x: 0,
                y: 1
            )
            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(tab.title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
