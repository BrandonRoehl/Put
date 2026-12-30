import SwiftUI

/// One Putboard tab with tinted glyph, active pill, lock state, inline rename, and context menu.
struct PutboardTabView: View {
    let board: PutboardSnapshot
    let isActive: Bool
    let isEditing: Bool
    let isLocked: Bool
    let store: OverlayStore
    @Binding var renameDraft: PutboardRenameDraft
    @FocusState.Binding var isNameFocused: Bool
    let onRequestDelete: (PutboardSnapshot) -> Void

    private var isCustom: Bool {
        board.isCustom
    }

    private var tint: Color {
        board.isClipboardHistory
            ? PutboardPalette.clipboardHistoryColor
            : board.color.color
    }

    private var accessibilityTabLabel: String {
        isLocked ? "\(board.name), locked" : board.name
    }

    var body: some View {
        Group {
            if isCustom {
                tabBody
                    .contextMenu {
                        tabMenu
                    }
                    .draggable(PutDragPayload.putboardTab(board.id))
            } else {
                tabBody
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
                store.beginRenamingPutboard(id: board.id)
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
            Button("Lock Putboard") {
                _ = store.lockPutboard(id: board.id)
            }
            .disabled(!config.isLockEnabled)
        }
        if config.offersUnlock {
            Button("Unlock Putboard…") {
                store.unlockPutboard(id: board.id)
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

    private var tabBody: some View {
        HStack(spacing: PutboardTabLayout.contentSpacing) {
            Image(systemName: "clipboard.fill")
                .font(.system(size: 12, weight: .medium))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(tint)
                .frame(width: PutboardTabLayout.iconWidth)
                .accessibilityHidden(true)
            if isEditing {
                nameField
                colorChoices
            } else {
                Text(board.name)
                    .font(.system(size: PutboardTabLayout.baseFontSize, weight: .medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                if isLocked {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: PutboardTabLayout.lockIconWidth)
                        .accessibilityHidden(true)
                }
            }
        }
        .padding(.horizontal, PutboardTabLayout.horizontalPadding)
        .padding(.vertical, 6)
        .background(Color.primary.opacity(isActive ? 0.15 : 0), in: Capsule())
        .contentShape(Capsule())
        .onTapGesture {
            guard !isEditing else { return }
            store.selectPutboard(id: board.id)
        }
        .accessibilityElement(children: isEditing ? .contain : .combine)
        .accessibilityLabel(accessibilityTabLabel)
        .accessibilityAddTraits(isActive ? [.isButton, .isSelected] : .isButton)
    }

    private var colorChoices: some View {
        HStack(spacing: PutboardTabLayout.colorDotSpacing) {
            colorOptions(inline: true) { color in
                Circle()
                    .fill(color.color)
                    .frame(
                        width: PutboardTabLayout.colorDotWidth,
                        height: PutboardTabLayout.colorDotWidth
                    )
                    .overlay {
                        if board.color == color {
                            Circle().strokeBorder(.white, lineWidth: 1.5)
                        }
                    }
            }
        }
    }

    @ViewBuilder
    private func colorOptions<Label: View>(
        inline: Bool = false,
        @ViewBuilder label: @escaping (PutboardPalette) -> Label
    ) -> some View {
        ForEach(PutboardPalette.allCases, id: \.self) { color in
            colorButton(for: color, inline: inline, label: { label(color) })
        }
    }

    @ViewBuilder
    private func colorButton<Label: View>(
        for color: PutboardPalette,
        inline: Bool,
        @ViewBuilder label: () -> Label
    ) -> some View {
        if inline {
            Button {
                recolor(color)
            } label: {
                label()
            }
            .buttonStyle(.plain)
            .focusable(false)
            .accessibilityLabel(color.displayName)
            .help(color.displayName)
        } else {
            Button {
                recolor(color)
            } label: {
                label()
            }
        }
    }

    private func recolor(_ color: PutboardPalette) {
        do {
            try store.recolorPutboard(id: board.id, color: color)
        } catch {
            store.showNotice("Could not change Putboard color.")
        }
    }

    private var nameField: some View {
        TextField("", text: $renameDraft.name)
            .textFieldStyle(.plain)
            .font(.system(size: PutboardTabLayout.baseFontSize, weight: .medium))
            .foregroundStyle(.primary)
            .frame(width: PutboardTabLayout.nameFieldWidth)
            .focused($isNameFocused)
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
            putboards: store.putboards
        )
        Task {
            isNameFocused = true
        }
    }

    private func commitName() {
        guard isEditing, store.editingPutboardID == board.id else { return }
        store.commitRename(of: board.id, to: renameDraft.name)
    }
}
