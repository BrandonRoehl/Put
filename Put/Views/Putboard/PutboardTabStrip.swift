import SwiftUI

private struct LeadingWidthKey: PreferenceKey {
    static var defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

/// Centered tab strip that scrolls horizontally with edge fades when overflowing.
struct PutboardTabStrip<Leading: View>: View {
    let store: OverlayStore
    let leading: Leading
    let onRequestDelete: (PutboardSnapshot) -> Void

    @State private var leadingWidth: CGFloat = 0
    @State private var renameDraft = PutboardRenameDraft()
    @State private var focusLossCommitToken = 0
    @State private var isPlusHovered = false
    @State private var renameFocusTask: Task<Void, Never>?
    @FocusState private var isRenameFieldFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let spacing = PutboardTabLayout.outerSpacing
    private let plusWidth = PutboardTabLayout.plusWidth

    init(
        store: OverlayStore,
        leading: Leading,
        onRequestDelete: @escaping (PutboardSnapshot) -> Void
    ) {
        self.store = store
        self.leading = leading
        self.onRequestDelete = onRequestDelete
    }

    var body: some View {
        GeometryReader { geometry in
            let fits = PutboardTabLayout.fits(
                putboards: store.putboards,
                editingPutboardID: store.editingPutboardID,
                lockedPutboardIDs: store.lockedPutboardIDs,
                leadingWidth: leadingWidth,
                availableWidth: geometry.size.width
            )
            HStack(spacing: spacing) {
                leading
                    .background(
                        GeometryReader { proxy in
                            Color.clear.preference(
                                key: LeadingWidthKey.self,
                                value: proxy.size.width
                            )
                        }
                    )
                    .onPreferenceChange(LeadingWidthKey.self) { width in
                        if leadingWidth != width {
                            leadingWidth = width
                        }
                    }
                if fits {
                    tabsRow
                } else {
                    scrollingTabs
                        .frame(maxWidth: .infinity)
                }
                plusButton
            }
            .frame(
                width: geometry.size.width,
                height: geometry.size.height,
                alignment: .center
            )
        }
        .onChange(of: store.editingPutboardID, initial: true) { _, id in
            renameDraft.sync(
                editingBoardID: id,
                putboards: store.putboards
            )
        }
        .onChange(of: isRenameFieldFocused) { _, focused in
            renameFocusTask?.cancel()
            renameFocusTask = nil
            focusLossCommitToken += 1
            guard !focused, let editingID = store.editingPutboardID else {
                return
            }
            let token = focusLossCommitToken
            renameFocusTask = Task { @MainActor in
                await Task.yield()
                guard !Task.isCancelled,
                    token == focusLossCommitToken,
                    !isRenameFieldFocused,
                    store.editingPutboardID == editingID
                else {
                    return
                }
                store.commitRename(of: editingID, to: renameDraft.name)
            }
        }
        .onDisappear {
            renameFocusTask?.cancel()
            renameFocusTask = nil
        }
    }

    private var tabsRow: some View {
        HStack(spacing: PutboardTabLayout.tabSpacing) {
            ForEach(store.putboards, id: \.id) { board in
                tabView(for: board)
            }
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    private var scrollingTabs: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: PutboardTabLayout.tabSpacing) {
                    ForEach(store.putboards, id: \.id) { board in
                        tabView(for: board)
                    }
                }
            }
            .mask(edgeFadeMask)
            .onAppear {
                proxy.scrollTo(store.activePutboardID, anchor: .center)
            }
            .onChange(of: store.activePutboardID) { _, newID in
                if reduceMotion {
                    proxy.scrollTo(newID, anchor: .center)
                } else {
                    withAnimation(.easeOut(duration: 0.18)) {
                        proxy.scrollTo(newID, anchor: .center)
                    }
                }
            }
        }
    }

    private func tabView(for board: PutboardSnapshot) -> some View {
        let isEditing = board.id == store.editingPutboardID
        let isLocked = store.isPutboardLocked(board.id)
        return PutboardTabView(
            board: board,
            isActive: board.id == store.activePutboardID,
            isEditing: isEditing,
            isLocked: isLocked,
            store: store,
            renameDraft: $renameDraft,
            isNameFocused: $isRenameFieldFocused,
            onRequestDelete: onRequestDelete
        )
        .frame(
            width: PutboardTabLayout.tabWidth(
                name: board.name,
                isEditing: isEditing,
                isLocked: isLocked
            )
        )
        .id(board.id)
    }

    private var edgeFadeMask: some View {
        HStack(spacing: 0) {
            LinearGradient(
                colors: [.clear, .black],
                startPoint: .leading,
                endPoint: .trailing
            )
            .frame(width: PutboardTabLayout.edgeFadeWidth)
            Rectangle()
                .fill(Color.black)
            LinearGradient(
                colors: [.black, .clear],
                startPoint: .leading,
                endPoint: .trailing
            )
            .frame(width: PutboardTabLayout.edgeFadeWidth)
        }
    }

    private var plusButton: some View {
        Button {
            _ = store.addPutboard()
        } label: {
            Image(systemName: "plus")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.primary)
                .frame(width: plusWidth, height: 28)
                .background(
                    Color.primary.opacity(isPlusHovered ? 0.1 : 0),
                    in: Circle()
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(PressFeedbackButtonStyle(reduceMotion: reduceMotion))
        .onHover { hovering in
            isPlusHovered = hovering
        }
        .animation(
            reduceMotion ? nil : .easeOut(duration: 0.12),
            value: isPlusHovered
        )
        .accessibilityLabel("Add Putboard")
        .help("Add Putboard")
    }
}
