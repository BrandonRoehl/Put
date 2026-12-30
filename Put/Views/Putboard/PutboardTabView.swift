import SwiftUI

/// One Putboard tab with tinted glyph, active pill, inline rename, and context menu.
struct PutboardTabView: View {
    let board: PutboardSnapshot
    let isActive: Bool
    let isEditing: Bool
    let store: OverlayStore
    @Binding var renameDraft: PutboardRenameDraft
    @FocusState.Binding var isNameFocused: Bool
    let onRequestDelete: (PutboardSnapshot) -> Void

    @State private var isHovered = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isCustom: Bool {
        board.isCustom
    }

    private var tint: Color {
        board.isClipboardHistory
            ? PutboardPalette.clipboardHistoryColor
            : board.color.color
    }

    var body: some View {
        Group {
            if isCustom {
                tabContent
                    .contextMenu {
                        Button("Rename") {
                            store.beginRenamingPutboard(id: board.id)
                        }
                        Menu("Change Color") {
                            colorOptions { color in
                                if board.color == color {
                                    Label(color.displayName, systemImage: "checkmark")
                                } else {
                                    Text(color.displayName)
                                }
                            }
                        }
                        Divider()
                        Button("Delete", role: .destructive) {
                            onRequestDelete(board)
                        }
                    }
                    .draggable(PutDragPayload.putboardTab(board.id))
            } else {
                tabContent
            }
        }
        .dropDestination(for: PutDragPayload.self) { items, _ in
            return handleDrop(items)
        }
    }

    @ViewBuilder
    private var tabContent: some View {
        if isEditing {
            tabBody
        } else {
            Button {
                store.selectPutboard(id: board.id)
            } label: {
                tabBody
            }
            .buttonStyle(PressFeedbackButtonStyle(reduceMotion: reduceMotion))
            .onHover { hovering in
                isHovered = hovering
            }
            .accessibilityLabel(Text(board.name))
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
        HStack(spacing: PutboardTabLayout.contentSpacing) {
            Image(systemName: iconName)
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
            }
        }
        .padding(.horizontal, PutboardTabLayout.horizontalPadding)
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
                            Circle().strokeBorder(Color.primary, lineWidth: 1.5)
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
            .accessibilityLabel("Putboard name")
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

    private func handleDrop(_ items: [PutDragPayload]) -> Bool {
        guard let payload = items.first else { return false }
        switch payload.kind {
        case .register(let registerID):
            try? store.moveRegister(id: registerID, to: board.id)
            return true
        case .registers(let registerIDs):
            try? store.moveRegisters(ids: registerIDs, to: board.id)
            return true
        case .putboardTab(let draggedID):
            guard isCustom else { return false }
            store.movePutboardTab(id: draggedID, to: board.id)
            return true
        }
    }
}
