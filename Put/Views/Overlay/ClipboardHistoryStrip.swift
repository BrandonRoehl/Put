import AppKit
import SwiftUI

private struct StripScrollMetrics: Equatable {
    var offsetX: CGFloat
    var viewportWidth: CGFloat
    var contentWidth: CGFloat
}

private final class StripMetricsBox {
    var value = StripScrollMetrics(offsetX: 0, viewportWidth: 0, contentWidth: 0)
}

/// Horizontal strip of the active RegisterBin's visible Register cards.
struct ClipboardHistoryStrip: View {
    let store: OverlayStore

    @State private var scrollPosition = ScrollPosition()
    @State private var metrics = StripMetricsBox()
    @State private var visibleRange: Range<Int> = 0..<0
    @State private var showsLeadingEdgeShadow = false
    @State private var showsTrailingEdgeShadow = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    private var edgeShadowColor: Color {
        Color.black.opacity(colorScheme == .dark ? 0.52 : 0.2)
    }

    private struct ScrollRequest: Equatable {
        let revision: Int
        let start: Int
        let reveal: Int
        let focusedIndex: Int?
    }

    private var scrollRequest: ScrollRequest {
        ScrollRequest(
            revision: store.displayedRevision,
            start: store.scrollToStartToken,
            reveal: store.scrollToSelectionToken,
            focusedIndex: store.focusedRegisterIndex
        )
    }

    var body: some View {
        GeometryReader { geometry in
            let cardHeight = OverlayLayout.registerCardHeight(
                forStripHeight: geometry.size.height
            )
            ZStack(alignment: .topLeading) {
                stripScrollView(geometry: geometry, cardHeight: cardHeight)
                if let state = store.emptyState, store.isPresented {
                    EmptyRegisterBinStateView(state: state)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
    }

    private func stripScrollView(
        geometry: GeometryProxy,
        cardHeight: CGFloat
    ) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: OverlayLayout.registerCardSpacing) {
                ForEach(store.visibleRegisterSummaries, id: \.id) { summary in
                    Group {
                        if let loaded = store.displayedRegister(for: summary.id),
                            let dragPayload = store.dragPayload(forRegisterID: summary.id)
                        {
                            card(for: loaded, height: cardHeight, dragPayload: dragPayload)
                        } else {
                            RegisterCardPlaceholderView()
                                .frame(
                                    width: OverlayLayout.registerCardWidth,
                                    height: cardHeight
                                )
                        }
                    }
                    .id(summary.id)
                }
            }
            .padding(.horizontal, OverlayLayout.registerStripHorizontalPadding)
            .padding(.vertical, OverlayLayout.registerStripVerticalPadding)
            .background(RegisterStripWheelMonitor())
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.18)) { content in
                content.opacity(store.isPreparingVisibleRegisters ? 0.8 : 1)
            }
        }
        // Let the overlay's rounded boundary clip card shadows instead of the strip.
        .scrollClipDisabled()
        .scrollPosition($scrollPosition)
        .onScrollGeometryChange(for: StripScrollMetrics.self) { geometry in
            StripScrollMetrics(
                offsetX: geometry.contentOffset.x,
                viewportWidth: geometry.containerSize.width,
                contentWidth: geometry.contentSize.width
            )
        } action: { _, newValue in
            metrics.value = newValue
            store.updateViewportGeometry(offset: newValue.offsetX, width: newValue.viewportWidth)
            updateEdgeShadows(from: newValue)
            updateVisibleRange(registerCount: store.visibleRegisterSummaries.count)
        }
        .overlay(alignment: .leading) {
            if showsLeadingEdgeShadow {
                StripEdgeShadow(color: edgeShadowColor, isLeading: true)
                    .transition(.opacity)
            }
        }
        .overlay(alignment: .trailing) {
            if showsTrailingEdgeShadow {
                StripEdgeShadow(color: edgeShadowColor, isLeading: false)
                    .transition(.opacity)
            }
        }
        .animation(
            reduceMotion ? nil : .easeInOut(duration: 0.34),
            value: showsLeadingEdgeShadow
        )
        .animation(
            reduceMotion ? nil : .easeInOut(duration: 0.34),
            value: showsTrailingEdgeShadow
        )
        .onAppear {
            metrics.value = StripScrollMetrics(
                offsetX: 0,
                viewportWidth: geometry.size.width,
                contentWidth: 0
            )
            store.updateViewportGeometry(offset: 0, width: geometry.size.width)
            updateVisibleRange(registerCount: store.visibleRegisterSummaries.count)
        }
        .task(id: visibleRange) {
            await store.setVisibleRange(visibleRange)
        }
        .onChange(of: scrollRequest) { previous, request in
            applyScrollRequest(request, previous: previous)
        }
    }

    private func updateEdgeShadows(from value: StripScrollMetrics) {
        let leading = value.offsetX > 0.5
        let trailing =
            value.viewportWidth > 0
            && value.offsetX + value.viewportWidth < value.contentWidth - 0.5
        if leading != showsLeadingEdgeShadow {
            showsLeadingEdgeShadow = leading
        }
        if trailing != showsTrailingEdgeShadow {
            showsTrailingEdgeShadow = trailing
        }
    }

    private func updateVisibleRange(registerCount: Int) {
        var newRange = RegisterStripViewport.visibleRange(
            contentOffsetX: metrics.value.offsetX,
            viewportWidth: metrics.value.viewportWidth,
            registerCount: registerCount
        )
        if newRange.isEmpty, registerCount > 0 {
            // Layout can briefly report the previous list's wider content offset.
            newRange = 0..<1
        }
        if newRange != visibleRange {
            visibleRange = newRange
        }
    }

    private func applyScrollRequest(_ request: ScrollRequest, previous: ScrollRequest) {
        guard store.isPresented else {
            scrollPosition.scrollTo(x: 0)
            return
        }
        // A reset clears its list synchronously, while its scroll belongs to the
        // revision that supplies the new cards.
        guard !store.isLoadingSummaries || request.revision == previous.revision else { return }
        let offset = metrics.value.offsetX
        let width = metrics.value.viewportWidth
        guard width > 0 else { return }

        let count = store.visibleRegisterSummaries.count
        let step = OverlayLayout.registerCardWidth + OverlayLayout.registerCardSpacing
        let contentWidth = count > 0
            ? CGFloat(count) * step - OverlayLayout.registerCardSpacing
                + 2 * OverlayLayout.registerStripHorizontalPadding
            : 0
        let current = min(offset, max(0, contentWidth - width))
        let started = request.start != previous.start
        let revealed = request.reveal != previous.reveal
        let replaced = request.revision != previous.revision
        let base = started ? 0 : current
        let target: CGFloat
        if let index = request.focusedIndex,
            (started || revealed || request.focusedIndex != previous.focusedIndex)
        {
            target = RegisterStripViewport.offsetRevealingCard(
                at: index, contentOffsetX: base, viewportWidth: width
            )
        } else {
            target = base
        }

        if replaced && target == offset {
            updateVisibleRange(registerCount: count)
        }
        guard target != offset || (scrollPosition.x.map { $0 != target } ?? false) else { return }
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.24)) {
            scrollPosition.scrollTo(x: target)
        }
    }

    private func card(
        for loaded: LoadedRegister,
        height: CGFloat,
        dragPayload: RegisterDragPayload
    ) -> some View {
        let registerID = loaded.snapshot.id
        let cardView = RegisterCardView(
            presentation: loaded.presentation,
            isSelected: store.isRegisterSelected(registerID),
            isFocused: store.isRegisterFocused(registerID),
            quickPasteBadge: store.quickPasteBadge(forRegisterID: registerID),
            plainTextModifierGlyph: store.activePlainTextGlyph,
            registerBinContext: store.registerBinContext(forRegisterID: registerID),
            onLocate: { referenceIndex in
                store.presentLocatePanel(
                    registerID: registerID,
                    referenceIndex: referenceIndex
                )
            },
            searchHighlightQuery: store.displayedSearchQuery,
            onTap: { action in
                switch action {
                case .commit:
                    store.commit(registerID: registerID)
                case .select:
                    store.selectRegister(registerID: registerID)
                case .toggleSelection:
                    store.toggleSelection(registerID: registerID)
                case .extendSelection:
                    store.extendSelection(to: registerID)
                }
            }
        )
        .frame(
            width: OverlayLayout.registerCardWidth,
            height: height
        )
        return
            cardView
            .background(
                RegisterCardContextClickMonitor {
                    store.prepareContextMenu(for: registerID)
                }
            )
            .popover(
                isPresented: Binding(
                    get: { store.isPreviewPresented(for: registerID) },
                    set: { presented in
                        if !presented { store.dismissPreview() }
                    }
                ),
                attachmentAnchor: .rect(.bounds),
                arrowEdge: .bottom
            ) {
                RegisterPreviewView(
                    loaded: loaded,
                    onLocate: { referenceIndex in
                        store.presentLocatePanel(
                            registerID: registerID,
                            referenceIndex: referenceIndex
                        )
                    },
                    onWindowNumberChange: { windowNumber in
                        store.setPreviewPopoverWindowNumber(windowNumber)
                    },
                    highlightQuery: store.displayedSearchQuery
                )
            }
            .draggable(dragPayload) {
                cardView.overlay(alignment: .topTrailing) {
                    if store.isRegisterSelected(registerID),
                        store.selectedRegisterIDsInVisibleOrder.count > 1
                    {
                        Text(store.selectedRegisterIDsInVisibleOrder.count, format: .number)
                            .font(.caption.bold())
                            .foregroundStyle(.white)
                            .padding(6)
                            .background(.blue, in: Circle())
                            .padding(6)
                    }
                }
            }
            .contextMenu {
                cardContextMenu(for: registerID, source: loaded.snapshot)
            }
    }

    @ViewBuilder
    private func cardContextMenu(
        for registerID: UUID,
        source: RegisterSnapshot
    ) -> some View {
        Menu("Move to Bin") {
            ForEach(store.contextMenuMoveDestinations(for: registerID, source: source), id: \.id) {
                board in
                Button(board.name) {
                    let target = store.prepareContextMenu(for: registerID)
                    if target.isBulk {
                        try? store.moveSelectedRegisters(to: board.id)
                    } else {
                        try? store.moveRegister(id: registerID, to: board.id)
                    }
                }
            }
        }
        Divider()
        Button("Delete", role: .destructive) {
            let target = store.prepareContextMenu(for: registerID)
            if target.isBulk {
                try? store.deleteSelectedRegisters()
            } else {
                try? store.deleteRegister(id: registerID)
            }
        }
    }
}

/// Soft scroll-edge shadow that fades toward the strip interior and vertically at its ends.
private struct StripEdgeShadow: View {
    let color: Color
    let isLeading: Bool

    var body: some View {
        LinearGradient(
            colors: isLeading ? [color, .clear] : [.clear, color],
            startPoint: .leading,
            endPoint: .trailing
        )
        .frame(width: 36)
        .mask(
            VStack(spacing: 0) {
                LinearGradient(
                    colors: [.clear, .black],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 16)
                Rectangle().fill(.black)
                LinearGradient(
                    colors: [.black, .clear],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 16)
            }
        )
        .allowsHitTesting(false)
    }
}

/// Routes conventional vertical mouse wheels to the horizontal Register strip.
private struct RegisterStripWheelMonitor: NSViewRepresentable {
    func makeNSView(context: Context) -> MonitorView { MonitorView() }

    func updateNSView(_ nsView: MonitorView, context: Context) {}

    final class MonitorView: NSView {
        private var eventMonitor: Any?

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            removeEventMonitor()
            guard window != nil else { return }
            eventMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) {
                [weak self] event in
                guard let self, let window = self.window, event.window === window,
                    let strip = self.enclosingScrollView,
                    let content = window.contentView
                else { return event }

                let point = content.convert(event.locationInWindow, from: nil)
                return RegisterStripWheelRouting.scroll(
                    strip: strip, hit: content.hitTest(point),
                    precise: event.hasPreciseScrollingDeltas, deltaY: event.scrollingDeltaY
                ) ? nil : event
            }
        }

        deinit { removeEventMonitor() }

        private func removeEventMonitor() {
            guard let eventMonitor else { return }
            NSEvent.removeMonitor(eventMonitor)
            self.eventMonitor = nil
        }
    }
}

enum RegisterStripWheelRouting {
    @discardableResult
    static func scroll(strip: NSScrollView, hit: NSView?, precise: Bool, deltaY: CGFloat) -> Bool {
        guard !precise, deltaY != 0, hit?.enclosingScrollView === strip else { return false }
        let clip = strip.contentView
        let maxX = max(0, (strip.documentView?.frame.width ?? 0) - clip.bounds.width)
        let x = min(max(clip.bounds.origin.x - deltaY * 40, 0), maxX)
        clip.scroll(to: NSPoint(x: x, y: clip.bounds.origin.y))
        strip.reflectScrolledClipView(clip)
        return true
    }
}

/// Reports right-clicks inside one Register card before SwiftUI opens its context menu
/// so selection targeting is settled before menu content is built.
private struct RegisterCardContextClickMonitor: NSViewRepresentable {
    let onRightClick: () -> Void

    func makeNSView(context: Context) -> MonitorView {
        let view = MonitorView()
        view.onRightClick = onRightClick
        return view
    }

    func updateNSView(_ nsView: MonitorView, context: Context) {
        nsView.onRightClick = onRightClick
    }

    final class MonitorView: NSView {
        var onRightClick: (() -> Void)?
        private var eventMonitor: Any?

        override func hitTest(_ point: NSPoint) -> NSView? {
            nil
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            removeEventMonitor()
            guard window != nil else { return }
            eventMonitor = NSEvent.addLocalMonitorForEvents(matching: [.rightMouseDown]) {
                [weak self] event in
                guard let self, let window = self.window, event.window === window else {
                    return event
                }
                let point = self.convert(event.locationInWindow, from: nil)
                if self.bounds.contains(point) {
                    self.onRightClick?()
                }
                return event
            }
        }

        deinit {
            removeEventMonitor()
        }

        private func removeEventMonitor() {
            guard let eventMonitor else { return }
            NSEvent.removeMonitor(eventMonitor)
            self.eventMonitor = nil
        }
    }
}
