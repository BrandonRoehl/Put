import SwiftUI

/// Horizontal strip of Clipboard History cards with keyboard selection scrolling.
struct ClipboardHistoryStrip: View {
    let store: OverlayStore

    var body: some View {
        GeometryReader { geometry in
            let cardHeight = max(150, geometry.size.height - 24)
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 14) {
                        ForEach(store.registers, id: \.id) { register in
                            RegisterCardView(
                                register: register,
                                isSelected: store.selectedRegisterID == register.id,
                                plainTextModifierGlyph: store.isPlainTextModifierHeld
                                    ? store.plainTextModifier.displayGlyph : nil,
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
                            .frame(width: 232, height: cardHeight)
                            .id(register.id)
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 12)
                }
                .onAppear {
                    if let firstID = store.registers.first?.id {
                        proxy.scrollTo(firstID, anchor: .leading)
                    }
                }
                .onChange(of: store.selectedRegisterID) { _, newID in
                    guard let newID else { return }
                    let anchor: UnitPoint =
                        newID == store.registers.first?.id ? .leading : .center
                    withAnimation(.easeOut(duration: 0.18)) {
                        proxy.scrollTo(newID, anchor: anchor)
                    }
                }
            }
        }
    }
}
