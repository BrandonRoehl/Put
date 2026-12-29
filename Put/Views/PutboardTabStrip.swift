import SwiftUI

private struct TabContentWidthKey: PreferenceKey {
    static var defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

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

    @State private var naturalWidth: CGFloat = 0
    @State private var leadingWidth: CGFloat = 0

    private let plusWidth: CGFloat = 28
    private let spacing: CGFloat = 8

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
            let fits =
                leadingWidth + spacing + naturalWidth + spacing + plusWidth
                <= geometry.size.width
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
            .frame(width: geometry.size.width, height: geometry.size.height, alignment: .center)
        }
    }

    private var tabsRow: some View {
        HStack(spacing: 4) {
            ForEach(store.putboards, id: \.id) { board in
                PutboardTabView(
                    board: board,
                    isActive: board.id == store.activePutboardID,
                    isEditing: board.id == store.editingPutboardID,
                    store: store,
                    onRequestDelete: onRequestDelete
                )
                .id(board.id)
            }
        }
        .fixedSize(horizontal: true, vertical: false)
        .background(
            GeometryReader { proxy in
                Color.clear.preference(key: TabContentWidthKey.self, value: proxy.size.width)
            }
        )
        .onPreferenceChange(TabContentWidthKey.self) { width in
            if naturalWidth != width {
                naturalWidth = width
            }
        }
    }

    private var scrollingTabs: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                tabsRow
            }
            .mask(edgeFadeMask)
            .onAppear {
                proxy.scrollTo(store.activePutboardID, anchor: .center)
            }
            .onChange(of: store.activePutboardID) { _, newID in
                withAnimation(.easeOut(duration: 0.18)) {
                    proxy.scrollTo(newID, anchor: .center)
                }
            }
        }
    }

    private var edgeFadeMask: some View {
        HStack(spacing: 0) {
            LinearGradient(
                colors: [.clear, .black],
                startPoint: .leading,
                endPoint: .trailing
            )
            .frame(width: 20)
            Rectangle()
                .fill(Color.black)
            LinearGradient(
                colors: [.black, .clear],
                startPoint: .leading,
                endPoint: .trailing
            )
            .frame(width: 20)
        }
    }

    private var plusButton: some View {
        Button {
            _ = store.addPutboard()
        } label: {
            Image(systemName: "plus")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white.opacity(0.9))
                .frame(width: plusWidth, height: 28)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Add Putboard")
        .help("Add Putboard")
    }
}
