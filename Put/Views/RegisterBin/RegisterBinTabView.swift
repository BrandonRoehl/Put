import SwiftUI

/// One RegisterBin tab with tinted glyph, active pill, lock state, inline rename, and context menu.
struct RegisterBinTabView: View {
    let board: RegisterBinSnapshot
    let isActive: Bool
    let isEditing: Bool
    let isLocked: Bool
    let store: OverlayStore
    @Binding var renameDraft: RegisterBinRenameDraft
    @FocusState.Binding var isNameFocused: Bool
    let onRequestDelete: (RegisterBinSnapshot) -> Void

    @State private var isHovered = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isCustom: Bool {
        board.isCustom
    }

    private var tint: Color {
        board.isClipboardHistory
            ? RegisterBinPalette.clipboardHistoryColor
            : board.color.color
    }

    private var accessibilityTabLabel: String {
        isLocked ? "\(board.name), locked" : board.name
    }

    var body: some View {
        Group {
            if isCustom {
                tabContent
                    .contextMenu {
                        tabMenu
                    }
                    .draggable(PutDragPayload.registerBinTab(board.id))
            } else {
                tabContent
                    .contextMenu {
                        tabMenu
                    }
            }
        }
        .dropDestination(for: PutDragPayload.self) { items, _ in
            store.handleDrop(items, onto: board.id)
        }
    }

    @ViewBuilder
    private var tabMenu: some View {
        let config = store.tabMenuConfiguration(for: board)
        if config.offersRename {
            Button("Rename") {
                store.beginRenamingRegisterBin(id: board.id)
            }
        }
        if config.offersChangeColor {
            Menu("Change Color") {
                colorOptions { color in
                    if board.color == color {
                        Label(color.displayName, systemImage: "checkmark")
                    } else {
                        Text(color.displayName)
                    }
                }
            }
        }
        if config.offersLock {
            Divider()
            Button("Lock Bin") {
                _ = store.lockRegisterBin(id: board.id)
            }
            .disabled(!config.isLockEnabled)
        }
        if config.offersUnlock {
            Button("Unlock Bin…") {
                store.unlockRegisterBin(id: board.id)
            }
            .disabled(!config.isUnlockEnabled)
        }
        if config.offersLock || config.offersUnlock,
            let reason = config.unavailableReason
        {
            Text(reason)
        }
        if config.offersLock {
            Divider()
        }
        if config.offersDelete {
            Button("Delete", role: .destructive) {
                onRequestDelete(board)
            }
        }
    }

    @ViewBuilder
    private var tabContent: some View {
        if isEditing {
            tabBody
        } else {
            Button {
                store.selectRegisterBin(id: board.id)
            } label: {
                tabBody
            }
            .buttonStyle(PressFeedbackButtonStyle(reduceMotion: reduceMotion))
            .onHover { hovering in
                isHovered = hovering
            }
            .accessibilityLabel(Text(accessibilityTabLabel))
            .accessibilityAddTraits(isActive ? .isSelected : [])
        }
    }

    private var iconName: String {
        if board.isClipboardHistory {
            return isActive ? "clipboard.fill" : "clipboard"
        }
        return isActive ? "square.stack.fill" : "square.stack"
    }

    private var tabBody: some View {
        HStack(spacing: RegisterBinTabLayout.contentSpacing) {
            Image(systemName: iconName)
                .font(.system(size: 12, weight: .medium))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(tint)
                .frame(width: RegisterBinTabLayout.iconWidth)
                .accessibilityHidden(true)
            if isEditing {
                nameField
                if isCustom {
                    colorChoices
                }
            } else {
                Text(board.name)
                    .font(.system(size: RegisterBinTabLayout.baseFontSize, weight: .medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                if isLocked {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: RegisterBinTabLayout.lockIconWidth)
                        .accessibilityHidden(true)
                }
            }
        }
        .padding(.horizontal, RegisterBinTabLayout.horizontalPadding)
        .padding(.vertical, 6)
        .background(Color.primary.opacity(backgroundOpacity), in: Capsule())
        .contentShape(Capsule())
        .animation(
            reduceMotion ? nil : .easeOut(duration: 0.12),
            value: backgroundOpacity
        )
    }

    private var backgroundOpacity: Double {
        if isActive { return 0.15 }
        return isHovered ? 0.08 : 0
    }

    private var colorChoices: some View {
        HStack(spacing: RegisterBinTabLayout.colorDotSpacing) {
            colorOptions(inline: true) { color in
                Circle()
                    .fill(color.color)
                    .frame(
                        width: RegisterBinTabLayout.colorDotWidth,
                        height: RegisterBinTabLayout.colorDotWidth
                    )
                    .overlay {
                        if board.color == color {
                            Circle().strokeBorder(Color.primary, lineWidth: 1.5)
                        }
                    }
            }
        }
    }

    @ViewBuilder
    private func colorOptions<Label: View>(
        inline: Bool = false,
        @ViewBuilder label: @escaping (RegisterBinPalette) -> Label
    ) -> some View {
        ForEach(RegisterBinPalette.allCases, id: \.self) { color in
            colorButton(for: color, inline: inline, label: { label(color) })
        }
    }

    @ViewBuilder
    private func colorButton<Label: View>(
        for color: RegisterBinPalette,
        inline: Bool,
        @ViewBuilder label: () -> Label
    ) -> some View {
        if inline {
            Button {
                recolor(color)
            } label: {
                label()
            }
            .buttonStyle(PressFeedbackButtonStyle(reduceMotion: reduceMotion))
            .focusable(false)
            .accessibilityLabel(color.displayName)
            .accessibilityAddTraits(
                board.color == color ? .isSelected : AccessibilityTraits()
            )
            .help(color.displayName)
        } else {
            Button {
                recolor(color)
            } label: {
                label()
            }
        }
    }

    private func recolor(_ color: RegisterBinPalette) {
        do {
            try store.recolorRegisterBin(id: board.id, color: color)
        } catch {
            store.showNotice("Could not change Bin color.")
        }
    }

    private var nameField: some View {
        TextField("", text: $renameDraft.name)
            .textFieldStyle(.plain)
            .font(.system(size: RegisterBinTabLayout.baseFontSize, weight: .medium))
            .foregroundStyle(.primary)
            .frame(width: RegisterBinTabLayout.nameFieldWidth)
            .focused($isNameFocused)
            .accessibilityLabel("Bin name")
            .onSubmit {
                commitName()
            }
            .onAppear {
                startEditing()
            }
            .onChange(of: isEditing) { _, editing in
                if editing { startEditing() }
            }
    }

    private func startEditing() {
        renameDraft.sync(
            editingBoardID: board.id,
            registerBins: store.registerBins
        )
        Task {
            isNameFocused = true
        }
    }

    private func commitName() {
        guard isEditing, store.editingRegisterBinID == board.id else { return }
        store.commitRename(of: board.id, to: renameDraft.name)
    }
}
