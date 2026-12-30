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
                tabBody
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
                tabBody
            }
        }
        .dropDestination(for: PutDragPayload.self) { items, _ in
            return handleDrop(items)
        }
    }

    private var tabBody: some View {
        HStack(spacing: PutboardTabLayout.contentSpacing) {
            Image(systemName: "clipboard.fill")
                .font(.system(size: 12, weight: .medium))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(tint)
                .frame(width: PutboardTabLayout.iconWidth)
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
        .background(Color.primary.opacity(isActive ? 0.15 : 0), in: Capsule())
        .contentShape(Capsule())
        .onTapGesture {
            guard !isEditing else { return }
            store.selectPutboard(id: board.id)
        }
        .accessibilityElement(children: isEditing ? .contain : .combine)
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
