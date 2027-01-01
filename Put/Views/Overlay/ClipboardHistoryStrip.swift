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
    @State private var displayedSummaries: [RegisterSummary] = []
    @State private var displayedEmptyState: RegisterBinEmptyState?
    @State private var hasDisplayedContent = false
    @State private var outgoing: OutgoingStripContent?
    @State private var outgoingOpacity: Double = 1
    @State private var outgoingFadeTask: Task<Void, Never>?
    @State private var revealSelectionToken = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    private var edgeShadowColor: Color {
        Color.black.opacity(colorScheme == .dark ? 0.52 : 0.2)
    }

    private enum StripTarget {
        case cards([RegisterSummary])
        case empty(RegisterBinEmptyState)
    }

    private enum StripTargetKey: Equatable {
        case cards([RegisterSummary])
        case empty(RegisterBinEmptyState)
    }

    private struct OutgoingStripContent: Identifiable {
        let id = UUID()
        let content: Content

        enum Content {
            case cards(
                [RegisterSummary],
                [UUID: LoadedRegister],
                offsetX: CGFloat,
                searchQuery: String,
                selectedIDs: Set<UUID>,
                focusedID: UUID?
            )
            case empty(RegisterBinEmptyState)
        }
    }

    private var targetContent: StripTarget? {
        if let emptyState = store.emptyState {
            return .empty(emptyState)
        }
        let summaries = store.visibleRegisterSummaries
        guard !summaries.isEmpty else { return nil }
        return .cards(summaries)
    }

    private var isShowingTargetList: Bool {
        displayedEmptyState == nil
            && displayedSummaries.map(\.id) == store.visibleRegisterSummaries.map(\.id)
    }

    private func targetKey(_ target: StripTarget) -> StripTargetKey {
        switch target {
        case .cards(let summaries): .cards(summaries)
        case .empty(let state): .empty(state)
        }
    }

    private func isTargetReady(_ target: StripTarget) -> Bool {
        switch target {
        case .empty:
            return true
        case .cards(let summaries):
            guard hasDisplayedContent else { return true }
            let prepared = RegisterStripViewport.preparedRange(
                for: visibleRange,
                registerCount: summaries.count
            )
            let ids = prepared.compactMap { index in
                summaries.indices.contains(index) ? summaries[index].id : nil
            }
            if ids.isEmpty {
                guard let first = summaries.first else { return true }
                return store.loadedRegister(for: first.id) != nil
            }
            return ids.allSatisfy { store.loadedRegister(for: $0) != nil }
        }
    }

    var body: some View {
        let target = targetContent
        let targetKey = target.map(targetKey)
        let targetReady = target.map(isTargetReady) ?? false
        GeometryReader { geometry in
            let cardHeight = OverlayLayout.registerCardHeight(
                forStripHeight: geometry.size.height
            )
            ZStack(alignment: .topLeading) {
                stripScrollView(geometry: geometry, cardHeight: cardHeight)
                if let displayedEmptyState {
                    EmptyRegisterBinStateView(state: displayedEmptyState)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                if let outgoing {
                    outgoingView(outgoing, geometry: geometry, cardHeight: cardHeight)
                        .opacity(outgoingOpacity)
                        .allowsHitTesting(false)
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .onAppear {
            updateVisibleRange(registerCount: store.visibleRegisterSummaries.count)
            syncDisplayedIfReady()
        }
        .onChange(of: targetKey) { _, _ in
            updateVisibleRange(registerCount: store.visibleRegisterSummaries.count)
            syncDisplayedIfReady()
        }
        .onChange(of: targetReady) { _, ready in
            guard ready else { return }
            syncDisplayedIfReady()
        }
        .onChange(of: revealSelectionToken) { _, _ in
            scrollToSelection()
        }
        .onChange(of: store.isPresented) { _, presented in
            if !presented { resetDisplayedContent() }
        }
        .onDisappear {
            outgoingFadeTask?.cancel()
            outgoingFadeTask = nil
        }
    }

    private func stripScrollView(
        geometry: GeometryProxy,
        cardHeight: CGFloat
    ) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: OverlayLayout.registerCardSpacing) {
                ForEach(displayedSummaries, id: \.id) { summary in
                    Group {
                        if let loaded = store.displayedRegister(for: summary.id) {
                            card(for: loaded, height: cardHeight)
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
            updateVisibleRange(registerCount: store.visibleRegisterSummaries.count)
            scrollToStart(animated: false)
        }
        .onChange(of: store.visibleRegisterSummaries.count) { _, newCount in
            updateVisibleRange(registerCount: newCount)
        }
        .task(id: visibleRange) {
            await store.setVisibleRange(visibleRange)
        }
        .onChange(of: store.scrollToStartToken) { _, _ in
            updateVisibleRangeForStart(
                registerCount: store.visibleRegisterSummaries.count
            )
            scrollToStart()
        }
        .onChange(of: store.scrollToSelectionToken) { _, _ in
            scrollToSelection()
        }
        .onChange(of: store.selectedRegisterID) { _, newID in
            guard let newID, isShowingTargetList else { return }
            scrollTo(newID)
        }
    }

    @ViewBuilder
    private func outgoingView(
        _ outgoing: OutgoingStripContent,
        geometry: GeometryProxy,
        cardHeight: CGFloat
    ) -> some View {
        switch outgoing.content {
        case .empty(let state):
            EmptyRegisterBinStateView(state: state)
                .frame(width: geometry.size.width, height: geometry.size.height)
        case .cards(
            let summaries,
            let loaded,
            let offsetX,
            let query,
            let selectedIDs,
            let focusedID
        ):
            HStack(spacing: OverlayLayout.registerCardSpacing) {
                ForEach(summaries, id: \.id) { summary in
                    if let item = loaded[summary.id] {
                        RegisterCardView(
                            presentation: item.presentation,
                            isSelected: selectedIDs.contains(summary.id),
                            isFocused: focusedID == summary.id,
                            searchHighlightQuery: query,
                            onTap: { _ in }
                        )
                        .frame(
                            width: OverlayLayout.registerCardWidth,
                            height: cardHeight
                        )
                    } else {
                        RegisterCardPlaceholderView()
                            .frame(
                                width: OverlayLayout.registerCardWidth,
                                height: cardHeight
                            )
                    }
                }
            }
            .padding(.horizontal, OverlayLayout.registerStripHorizontalPadding)
            .padding(.vertical, OverlayLayout.registerStripVerticalPadding)
            .offset(x: -offsetX)
            .frame(
                width: geometry.size.width,
                height: geometry.size.height,
                alignment: .topLeading
            )
            .clipped()
        }
    }

    private func syncDisplayedIfReady() {
        guard let target = targetContent, isTargetReady(target) else { return }
        switch target {
        case .empty(let state):
            guard !(displayedEmptyState == state && displayedSummaries.isEmpty) else { return }
            transition(to: target)
        case .cards(let summaries):
            let sameCards =
                displayedEmptyState == nil
                && displayedSummaries.map(\.id) == summaries.map(\.id)
            guard !sameCards else { return }
            transition(to: target)
        }
    }

    private func transition(to target: StripTarget) {
        if hasDisplayedContent, !reduceMotion, let previous = makeOutgoing() {
            outgoingFadeTask?.cancel()
            outgoing = previous
            outgoingOpacity = 1
        } else if reduceMotion {
            outgoingFadeTask?.cancel()
            outgoingFadeTask = nil
            outgoing = nil
            outgoingOpacity = 1
        }
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.26)) {
            switch target {
            case .cards(let summaries):
                displayedEmptyState = nil
                displayedSummaries = summaries
            case .empty(let state):
                displayedSummaries = []
                displayedEmptyState = state
            }
        }
        if case .cards = target {
            revealSelectionToken += 1
        }
        hasDisplayedContent = true
        guard !reduceMotion, let outgoing else { return }
        let outgoingID = outgoing.id
        outgoingFadeTask = Task { @MainActor in
            await Task.yield()
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.15)) {
                outgoingOpacity = 0
            }
            try? await Task.sleep(for: .milliseconds(160))
            guard !Task.isCancelled, self.outgoing?.id == outgoingID else { return }
            self.outgoing = nil
            self.outgoingOpacity = 1
        }
    }

    private func makeOutgoing() -> OutgoingStripContent? {
        if let displayedEmptyState {
            return OutgoingStripContent(content: .empty(displayedEmptyState))
        }
        guard !displayedSummaries.isEmpty else { return nil }
        var loaded: [UUID: LoadedRegister] = [:]
        for summary in displayedSummaries {
            if let item = store.displayedRegister(for: summary.id) {
                loaded[summary.id] = item
            }
        }
        return OutgoingStripContent(
            content: .cards(
                displayedSummaries,
                loaded,
                offsetX: metrics.value.offsetX,
                searchQuery: store.searchQuery,
                selectedIDs: store.selectedRegisterIDs,
                focusedID: store.selectedRegisterID
            )
        )
    }

    private func resetDisplayedContent() {
        outgoingFadeTask?.cancel()
        outgoingFadeTask = nil
        outgoing = nil
        outgoingOpacity = 1
        displayedSummaries = []
        displayedEmptyState = nil
        hasDisplayedContent = false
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

    private func updateVisibleRangeForStart(registerCount: Int) {
        var newRange = RegisterStripViewport.visibleRange(
            contentOffsetX: 0,
            viewportWidth: metrics.value.viewportWidth,
            registerCount: registerCount
        )
        if newRange.isEmpty, registerCount > 0 {
            newRange = 0..<1
        }
        if newRange != visibleRange {
            visibleRange = newRange
        }
    }

    private func updateVisibleRange(registerCount: Int) {
        var newRange = RegisterStripViewport.visibleRange(
            contentOffsetX: metrics.value.offsetX,
            viewportWidth: metrics.value.viewportWidth,
            registerCount: registerCount
        )
        if newRange.isEmpty, registerCount > 0 {
            // A held list can leave a stale horizontal offset larger than the
            // new target. Report its first card so the target still loads.
            newRange = 0..<1
        }
        if newRange != visibleRange {
            visibleRange = newRange
        }
    }

    private func scrollToStart(animated: Bool = true) {
        if reduceMotion || !animated {
            scrollPosition.scrollTo(x: 0)
        } else {
            withAnimation(.easeInOut(duration: 0.26)) {
                scrollPosition.scrollTo(x: 0)
            }
        }
    }

    private func scrollToSelection() {
        guard isShowingTargetList else { return }
        guard let selectedID = store.selectedRegisterID else {
            scrollToStart()
            return
        }
        scrollTo(selectedID)
    }

    private func scrollTo(_ id: UUID) {
        guard let index = displayedSummaries.firstIndex(where: { $0.id == id }),
            metrics.value.viewportWidth > 0
        else { return }

        let offset = metrics.value.offsetX
        let target = RegisterStripViewport.offsetRevealingCard(
            at: index,
            contentOffsetX: offset,
            viewportWidth: metrics.value.viewportWidth
        )

        // A previous animation can still be headed away from the newly focused card.
        if target == offset {
            guard let pendingOffset = scrollPosition.x,
                pendingOffset
                    != RegisterStripViewport.offsetRevealingCard(
                        at: index,
                        contentOffsetX: pendingOffset,
                        viewportWidth: metrics.value.viewportWidth
                    )
            else { return }
        }

        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.24)) {
            scrollPosition.scrollTo(x: target)
        }
    }

    private func card(
        for loaded: LoadedRegister,
        height: CGFloat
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
            searchHighlightQuery: store.searchQuery,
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
                    highlightQuery: store.searchQuery
                )
            }
            .draggable(store.dragPayload(for: loaded.snapshot)) {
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
