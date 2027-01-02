import AppKit
import Foundation
import Observation

/// Presentation, RegisterBin, and selection state for the RegisterBin overlay.
///
/// The app composition injects a background `RegisterLoading` so the overlay
/// lists lightweight summaries and loads full Register payloads only for the
/// visible viewport. Previews and deterministic tests inject a local adapter
/// through the same seam. `store` remains optional for RegisterBin mutations and
/// store-free previews.
@Observable
final class OverlayStore {
	var isPresented = false
	var registerBins: [RegisterBinSnapshot] = [.clipboardHistory()]
	/// Device-local locked RegisterBin UUIDs. Never part of canonical snapshots or CloudKit projection.
	var lockedRegisterBinIDs: Set<UUID> = [] {
		didSet { invalidateSelectionOrderCache() }
	}
	/// Session-only unlocks, cleared on every overlay dismissal.
	var sessionUnlockedRegisterBinIDs: Set<UUID> = [] {
		didSet { invalidateSelectionOrderCache() }
	}
	var activeRegisterBinID: UUID = RegisterBinIdentifiers
		.clipboardHistory
	var activeRegisterSummaries: [RegisterSummary] = []
	var visibleRegisterSummaries: [RegisterSummary] = [] {
		didSet {
			visibleRegisterIDs = visibleRegisterSummaries.map(\.id)
			var owners: Set<UUID> = []
			var indices = [UUID: Int](
				minimumCapacity: visibleRegisterSummaries.count
			)
			for (index, summary) in visibleRegisterSummaries.enumerated() {
				indices[summary.id] = indices[summary.id] ?? index
				if let owner = summary.registerBinID { owners.insert(owner) }
			}
			visibleRegisterBinOwners = owners
			visibleRegisterIndices = indices
			invalidateSelectionOrderCache()
		}
	}
	private(set) var visibleRegisterIDs: [UUID] = []
	private(set) var visibleRegisterBinOwners: Set<UUID> = []
	private(set) var visibleRegisterIndices: [UUID: Int] = [:]
	var displayedRevision = 0
	var displayedSearchQuery = ""
	var displayedScope: [UUID] = []
	var displayedHasSearchCriteria = false
	// Dismissal drops all summaries and payloads. Keep the counts used by
	// empty-state and modifier feedback until the next presentation.
	var dismissedRegisterCounts: (active: Int, visible: Int)?
	var isPreparingVisibleRegisters = false
	@ObservationIgnored var viewportGeometry: (offset: CGFloat, width: CGFloat)?

	var isLoadingSummaries = false
	var loadedRegisters: [UUID: LoadedRegister] = [:] {
		didSet {
			guard let previewed = previewRegisterID,
				loadedRegisters[previewed] == nil
			else { return }
			dismissPreview()
		}
	}
	var selection = RegisterSelection.empty {
		didSet { invalidateSelectionOrderCache() }
	}
	@ObservationIgnored
	var cachedSelectedRegisterIDsInVisibleOrder: [UUID]?
	@ObservationIgnored
	var selectionOrderingPassCount = 0

	var previewRegisterID: UUID?
	var plainTextModifier: PlainTextModifier = .shift
	var quickPasteModifier: PlainTextModifier = .command
	var alwaysPastePlainText = false
	var isPlainTextModifierHeld = false
	var isQuickPasteModifierHeld = false
	var isSearchExpanded = false
	var isSearchFieldFocused = false
	var editingRegisterBinID: UUID?
	var searchResetToken = 0
	var searchSeedText = ""
	var searchSeedToken = 0
	var searchFocusToken = 0
	var searchTypedTextToken = 0
	@ObservationIgnored
	var pendingSearchTypedText = ""
	var scrollToStartToken = 0
	var scrollToSelectionToken = 0
	let search: OverlaySearch

	@ObservationIgnored
	let store: (any PutStore)?

	@ObservationIgnored
	let fileReferences: (any FileReferenceServicing)?

	@ObservationIgnored
	let loader: any RegisterLoading

	@ObservationIgnored
	let unlockProvider: any RegisterBinUnlockProviding

	@ObservationIgnored
	var pendingUnlockTask: Task<Void, Never>?

	@ObservationIgnored
	var onAuthenticationChange: (() -> Void)?

	@ObservationIgnored
	var unlockActionGeneration = 0

	@ObservationIgnored
	let registerBinAccess: any RegisterBinAccessProviding

	@ObservationIgnored
	let dragProvider: RegisterDragProvider

	@ObservationIgnored
	var searchSelectionBeforeSearch: UUID?

	@ObservationIgnored
	var searchSessionDidMutate = false

	@ObservationIgnored
	var previewPopoverWindowNumber: Int?

	@ObservationIgnored
	var filterPopoverWindowNumber: Int?
	var isFilterPopoverPresented = false
	var filterPopoverDismissToken = 0
	var isSuggestionListPresented = false
	var suggestionListDismissToken = 0

	@ObservationIgnored
	var viewportLoadGeneration = 0

	@ObservationIgnored
	var registerDataGeneration = 0

	@ObservationIgnored
	var nextViewportRequestID = 0

	@ObservationIgnored
	var viewportRequests: [Int: ViewportLoadRequest] = [:]

	@ObservationIgnored
	var inFlightViewportRequests: [UUID: Int] = [:]

	/// Test seam: reports requests that joined an existing in-flight viewport read.
	@ObservationIgnored
	var viewportRequestReuseObserver: ((ViewportRequestReuse) -> Void)?

	@ObservationIgnored
	var registerActionGeneration = 0

	@ObservationIgnored
	var pendingRegisterActionTask: Task<RegisterSnapshot?, Never>?

	@ObservationIgnored
	var visibleIndexRange: Range<Int> = 0..<0

	@ObservationIgnored
	var onCommit: ((RegisterSnapshot) -> Void)?

	@ObservationIgnored
	var onStoreMutated: (() -> Void)?

	@ObservationIgnored
	var onNotice: ((ToastSpec) -> Void)?

	init(
		store: (any PutStore)? = nil,
		fileReferences: (any FileReferenceServicing)? = nil,
		loader: any RegisterLoading,
		unlockProvider: (any RegisterBinUnlockProviding)? = nil,
		registerBinAccess: (any RegisterBinAccessProviding)? = nil,
		imageExporter: (any ImageFileExporting)? = nil,
		onCommit: ((RegisterSnapshot) -> Void)? = nil,
		now: @escaping @Sendable () -> Date = Date.init,
		calendar: Calendar = .current
	) {
		self.store = store
		self.fileReferences = fileReferences
		self.loader = loader
		self.unlockProvider =
			unlockProvider ?? SystemRegisterBinUnlockProvider()
		self.registerBinAccess =
			registerBinAccess ?? UnrestrictedRegisterBinAccess()
		self.dragProvider = RegisterDragProvider(
			imageExporter: imageExporter,
			fileResolver: fileReferences?.commitFileResolver
		)
		self.onCommit = onCommit
		self.search = OverlaySearch(
			loader: loader,
			now: now,
			calendar: calendar
		)
	}
}
