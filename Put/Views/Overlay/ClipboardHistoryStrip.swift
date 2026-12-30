import SwiftUI

/// Horizontal strip of the active Putboard's visible Register cards.
struct ClipboardHistoryStrip: View {
    let store: OverlayStore

    var body: some View {
        GeometryReader { geometry in
            let cardHeight = max(150, geometry.size.height - 24)
            let visibleRegisters = store.visibleRegisters
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 14) {
                        ForEach(Array(visibleRegisters.enumerated()), id: \.element.id) {
                            index, register in
                            card(for: register, slot: index + 1, height: cardHeight)
                                .id(register.id)
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 12)
                }
                .onAppear {
                    scrollToStart(proxy)
                }
                .onChange(of: store.scrollToStartToken) { _, _ in
                    scrollToStart(proxy)
                }
                .onChange(of: store.scrollToSelectionToken) { _, _ in
                    scrollToSelection(proxy)
                }
                .onChange(of: store.selectedRegisterID) { _, newID in
                    guard let newID else { return }
                    scrollTo(newID, proxy: proxy)
                }
            }
        }
    }

    private func scrollToStart(_ proxy: ScrollViewProxy) {
        if let firstID = store.visibleRegisters.first?.id {
            proxy.scrollTo(firstID, anchor: .leading)
        }
    }

    private func scrollToSelection(_ proxy: ScrollViewProxy) {
        guard let selectedID = store.selectedRegisterID else {
            scrollToStart(proxy)
            return
        }
        scrollTo(selectedID, proxy: proxy)
    }

    private func scrollTo(_ id: UUID, proxy: ScrollViewProxy) {
        let anchor: UnitPoint =
            id == store.visibleRegisters.first?.id ? .leading : .center
        withAnimation(.easeOut(duration: 0.18)) {
            proxy.scrollTo(id, anchor: anchor)
        }
    }

    private func card(
        for register: RegisterSnapshot,
        slot: Int,
        height: CGFloat
    ) -> some View {
        RegisterCardView(
            register: register,
            isSelected: store.selectedRegisterID == register.id,
            quickPasteBadge: store.quickPasteBadge(for: slot),
            plainTextModifierGlyph: store.activePlainTextGlyph,
            missingReferences: store.missingReferences(for: register.id),
            onLocate: { referenceIndex in
                store.presentLocatePanel(
                    registerID: register.id,
                    referenceIndex: referenceIndex
                )
            }
        ) {
            store.commit(registerID: register.id)
        }
        .frame(width: 232, height: height)
        .draggable(PutDragPayload.register(register.id))
        .contextMenu {
            Menu("Move to Putboard") {
                ForEach(store.otherPutboards(for: register), id: \.id) { board in
                    Button(board.name) {
                        try? store.moveRegister(id: register.id, to: board.id)
                    }
                }
            }
            Divider()
            Button("Delete", role: .destructive) {
                try? store.deleteRegister(id: register.id)
            }
        }
    }
}
