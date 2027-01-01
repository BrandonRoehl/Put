#if PUT_SPARKLE_SUPPORTED
import AppKit
import Foundation
import Observation

/// Installed bundle identity shown in the Updates tab.
struct UpdateInstalledVersion: Equatable, Sendable {
    let displayVersion: String
    let buildVersion: String

    static func current(bundle: Bundle = .main) -> UpdateInstalledVersion {
        let info = bundle.infoDictionary ?? [:]
        let display = (info["CFBundleShortVersionString"] as? String) ?? "Unknown"
        let build = (info["CFBundleVersion"] as? String) ?? "Unknown"
        return UpdateInstalledVersion(displayVersion: display, buildVersion: build)
    }
}

/// Stage Sparkle reports for an offered update.
enum UpdateOfferStage: Equatable, Sendable {
    case notDownloaded
    case downloaded
    case installing
}

/// Immutable presentation snapshot of one Sparkle offer.
struct UpdateOffer: Equatable, Sendable {
    let displayVersion: String
    let buildVersion: String
    let stage: UpdateOfferStage
    let userInitiated: Bool

    var isReadyToRestart: Bool {
        stage == .installing
    }
}

/// User choice reported by Sparkle for an update offer.
enum UpdateUserChoice: Equatable, Sendable {
    case install
    case dismiss
    case skip
}

/// Events emitted by the Sparkle adapter on the main actor.
enum UpdateAdapterEvent: Equatable, Sendable {
    case willHandleUpdate(UpdateOffer, handleShowingUpdate: Bool)
    case didNotFindUpdate
    case didFinishUpdateCheck(noUpdate: Bool, failed: Bool)
    case userDidMakeChoice(UpdateUserChoice, UpdateOffer)
    case didReceiveUserAttention(UpdateOffer)
    case willFinishSession
}

/// Supported scheduled check intervals.
enum UpdateCheckFrequency: TimeInterval, CaseIterable, Equatable, Sendable {
    case hourly = 3600
    case daily = 86400
    case weekly = 604800
    case monthly = 2592000

    var seconds: TimeInterval { rawValue }

    var title: String {
        switch self {
        case .hourly: "Hourly"
        case .daily: "Daily"
        case .weekly: "Weekly"
        case .monthly: "Monthly"
        }
    }
}

/// Presentation constants for the Updates tab and release history action.
enum UpdatePresentation {
    static let releaseHistoryURL = URL(string: "https://github.com/BrandonRoehl/Put/releases")!
    static let neverChecked = "Never"
    static let defaultInterval = UpdateCheckFrequency.daily.seconds
}

/// One app-lifetime MainActor controller owning the observable update presentation.
@MainActor
@Observable
final class UpdateController {
    private enum ReconciliationReason {
        case activation
        case stateChange
        case invalidateAll
    }

    private struct NotificationCandidate {
        let buildVersion: String
        let identifier: String
        let request: UpdateNotificationRequest?
    }

    @ObservationIgnored private var adapter: (any UpdateAdapting)?
    @ObservationIgnored private var didStart = false
    @ObservationIgnored private var lastOfferAction: (offer: UpdateOffer, time: ContinuousClock.Instant)?
    @ObservationIgnored private var notificationService: (any UpdateNotificationServicing)?
    @ObservationIgnored private let notificationLedger: UpdateNotificationLedger
    @ObservationIgnored private let notificationDefaults: UserDefaults
    @ObservationIgnored private var notificationWorkTail: Task<Void, Never>?
    @ObservationIgnored private var notificationWorkVersion = 0
    @ObservationIgnored private var notificationGeneration = 0
    @ObservationIgnored private var activationRefreshQueued = false
    @ObservationIgnored private var retryNotificationOnActivation = false
    @ObservationIgnored private var requestOwners: [String: Int] = [:]
    @ObservationIgnored private var teardownGeneration = 0
    @ObservationIgnored private var pendingNotificationClickBuild: String?
    @ObservationIgnored private var didRequestNotificationAuthorization = false
    @ObservationIgnored private var isTornDown = false

    let unavailableReason: String?
    let installedVersion: UpdateInstalledVersion
    private(set) var canCheckForUpdates: Bool
    private(set) var sessionInProgress: Bool
    private(set) var lastUpdateCheckDate: Date?
    private(set) var offer: UpdateOffer?
    private(set) var isChecking = false
    private(set) var isUpToDate = false
    private(set) var lastCheckFailed = false
    private(set) var skippedDisplayVersion: String?
    private(set) var automaticallyChecksForUpdates: Bool
    private(set) var updateCheckInterval: TimeInterval
    private(set) var automaticallyDownloadsUpdates: Bool
    private(set) var allowsAutomaticUpdates: Bool
    private(set) var updateRemindersEnabled: Bool
    private(set) var notificationAuthorization: UpdateNotificationAuthorization = .notDetermined

    init(
        adapter: any UpdateAdapting,
        installedVersion: UpdateInstalledVersion = .current(),
        notificationService: (any UpdateNotificationServicing)? = nil,
        defaults: UserDefaults = .standard
    ) {
        self.adapter = adapter
        self.installedVersion = installedVersion
        self.notificationService = notificationService
        self.notificationDefaults = defaults
        self.notificationLedger = UpdateNotificationLedger(defaults: defaults)
        self.unavailableReason = nil
        self.canCheckForUpdates = adapter.canCheckForUpdates
        self.sessionInProgress = adapter.sessionInProgress
        self.lastUpdateCheckDate = adapter.lastUpdateCheckDate
        self.offer = nil
        self.automaticallyChecksForUpdates = adapter.automaticallyChecksForUpdates
        self.updateCheckInterval = adapter.updateCheckInterval
        self.automaticallyDownloadsUpdates = adapter.automaticallyDownloadsUpdates
        self.allowsAutomaticUpdates = adapter.allowsAutomaticUpdates
        self.updateRemindersEnabled =
            (defaults.object(
                forKey: UpdateNotificationPresentation.remindersEnabledDefaultsKey
            ) as? Bool) ?? true
        adapter.onStateChange = { [weak self] in
            self?.refresh()
        }
        adapter.onEvent = { [weak self] event in
            self?.handle(event)
        }
        notificationService?.installDelegate { [weak self] identifier in
            self?.handleNotificationClick(identifier: identifier)
        }
    }

    init(
        unavailableReason: String,
        installedVersion: UpdateInstalledVersion = .current(),
        notificationService: (any UpdateNotificationServicing)? = nil,
        defaults: UserDefaults = .standard
    ) {
        self.adapter = nil
        self.installedVersion = installedVersion
        self.notificationService = notificationService
        self.notificationDefaults = defaults
        self.notificationLedger = UpdateNotificationLedger(defaults: defaults)
        self.unavailableReason = unavailableReason
        self.canCheckForUpdates = false
        self.sessionInProgress = false
        self.lastUpdateCheckDate = nil
        self.offer = nil
        self.automaticallyChecksForUpdates = false
        self.updateCheckInterval = UpdatePresentation.defaultInterval
        self.automaticallyDownloadsUpdates = false
        self.allowsAutomaticUpdates = false
        self.updateRemindersEnabled =
            (defaults.object(
                forKey: UpdateNotificationPresentation.remindersEnabledDefaultsKey
            ) as? Bool) ?? true
        notificationService?.installDelegate { [weak self] identifier in
            self?.handleNotificationClick(identifier: identifier)
        }
    }

    var isAvailable: Bool {
        adapter != nil
    }

    /// Sparkle's current permission to start or resume an update check.
    var canCheck: Bool {
        isAvailable && canCheckForUpdates
    }

    /// Whether the current primary menu/Settings action can be invoked.
    var canPerformPrimaryAction: Bool {
        guard isAvailable else { return false }
        if offer != nil {
            return canCheckForUpdates
        }
        if isChecking {
            return false
        }
        return canCheckForUpdates
    }

    /// Current menu/Settings action title according to the feature precedence table.
    var menuTitle: String {
        guard isAvailable else { return "Check for Updates…" }
        if let offer {
            if offer.isReadyToRestart {
                return "Restart to Update to \(offer.displayVersion)…"
            }
            return "Update to \(offer.displayVersion)…"
        }
        if isChecking {
            return "Checking for Updates…"
        }
        return "Check for Updates…"
    }

    /// Truthful status for the Updates tab; never claims current before a successful check.
    var statusText: String {
        if let unavailableReason {
            return unavailableReason
        }
        if isChecking {
            return "Checking for updates…"
        }
        if let offer {
            if offer.isReadyToRestart {
                return "Update \(offer.displayVersion) is ready to restart."
            }
            return "Update \(offer.displayVersion) is available."
        }
        if lastCheckFailed {
            return "The last update check failed. Check your connection and try again."
        }
        if isUpToDate {
            return "Put is up to date."
        }
        if let skippedDisplayVersion {
            return "Update \(skippedDisplayVersion) was skipped."
        }
        // Sparkle persists the attempt date, which alone doesn't establish success.
        if lastUpdateCheckDate != nil {
            return "Last check result unavailable."
        }
        return "Updates have not been checked yet."
    }

    /// Localized last-check date, or Never before Sparkle has checked.
    var lastCheckText: String {
        guard let lastUpdateCheckDate else {
            return UpdatePresentation.neverChecked
        }
        return lastUpdateCheckDate.formatted(date: .abbreviated, time: .shortened)
    }

    /// Automatic install cannot be effective while scheduled checking is off.
    var effectiveAutomaticallyDownloadsUpdates: Bool {
        automaticallyChecksForUpdates && automaticallyDownloadsUpdates
    }

    /// Starts the injected adapter at most once.
    func start() {
        guard let adapter, !didStart else { return }
        didStart = true
        adapter.start()
        refresh()
        reconcileNotifications()
        if let pending = pendingNotificationClickBuild {
            pendingNotificationClickBuild = nil
            processNotificationClick(build: pending)
        }
    }

    /// Revalidates Sparkle's current permission before invoking the primary action.
    func checkForUpdates(at now: ContinuousClock.Instant = .now) {
        guard let adapter else { return }
        canCheckForUpdates = adapter.canCheckForUpdates
        guard canPerformPrimaryAction else { return }
        if let offer {
            // Sparkle may stay eligible while focusing a deferred offer. Treat a
            // double-click as one action, even across separate event callbacks.
            if let previous = lastOfferAction, previous.offer == offer,
                now - previous.time < .seconds(NSEvent.doubleClickInterval)
            {
                return
            }
            lastOfferAction = (offer, now)
        } else {
            lastOfferAction = nil
            isChecking = true
            lastCheckFailed = false
        }
        adapter.checkForUpdates()
        refresh()
    }

    func setAutomaticallyChecksForUpdates(_ enabled: Bool) {
        guard let adapter else { return }
        adapter.automaticallyChecksForUpdates = enabled
        if !enabled {
            adapter.automaticallyDownloadsUpdates = false
        }
        refresh()
        if enabled {
            requestNotificationAuthorizationIfNeeded()
        } else {
            reconcileNotifications(invalidateAll: true)
        }
    }

    func setUpdateCheckInterval(_ interval: TimeInterval) {
        guard let adapter else { return }
        adapter.updateCheckInterval = interval
        refresh()
    }

    func setAutomaticallyDownloadsUpdates(_ enabled: Bool) {
        guard let adapter, adapter.automaticallyChecksForUpdates else {
            refresh()
            return
        }
        adapter.automaticallyDownloadsUpdates = enabled
        refresh()
        reconcileNotifications()
    }

    func setUpdateRemindersEnabled(_ enabled: Bool) {
        updateRemindersEnabled = enabled
        notificationDefaults.set(
            enabled,
            forKey: UpdateNotificationPresentation.remindersEnabledDefaultsKey
        )
        if enabled {
            requestNotificationAuthorizationIfNeeded()
            reconcileNotifications()
        } else {
            reconcileNotifications(invalidateAll: true)
        }
    }

    /// Refreshes authorization on app activation without prompting.
    func handleAppActivation() {
        guard notificationService != nil, !isTornDown, !activationRefreshQueued else { return }
        activationRefreshQueued = true
        let generation = notificationGeneration
        enqueueNotificationWork { [weak self] in
            guard let self else { return }
            self.activationRefreshQueued = false
            await self.performReconcile(generation: generation, reason: .activation)
        }
    }

    /// First interactive launch or interactive reopen: request authorization only while undetermined.
    func handleInteractiveUse() {
        guard isAvailable, automaticallyChecksForUpdates, updateRemindersEnabled else { return }
        requestNotificationAuthorizationIfNeeded()
    }

    func openNotificationSettings() {
        notificationService?.openNotificationSettings()
    }

    /// Routes a notification click through the live controller without toggling the overlay.
    func handleNotificationClick(identifier: String) {
        guard let build = UpdateNotificationPresentation.build(fromIdentifier: identifier) else {
            return
        }
        guard didStart else {
            pendingNotificationClickBuild = build
            return
        }
        processNotificationClick(build: build)
    }

    func refresh() {
        let previousChecks = automaticallyChecksForUpdates
        let previousDownloads = automaticallyDownloadsUpdates
        canCheckForUpdates = adapter?.canCheckForUpdates ?? false
        sessionInProgress = adapter?.sessionInProgress ?? false
        lastUpdateCheckDate = adapter?.lastUpdateCheckDate
        automaticallyChecksForUpdates = adapter?.automaticallyChecksForUpdates ?? false
        updateCheckInterval =
            adapter?.updateCheckInterval ?? UpdatePresentation.defaultInterval
        automaticallyDownloadsUpdates = adapter?.automaticallyDownloadsUpdates ?? false
        allowsAutomaticUpdates = adapter?.allowsAutomaticUpdates ?? false
        if adapter == nil {
            isChecking = false
            offer = nil
        }
        if adapter != nil,
            previousChecks != automaticallyChecksForUpdates
                || previousDownloads != automaticallyDownloadsUpdates
        {
            reconcileNotifications(invalidateAll: !automaticallyChecksForUpdates)
        }
    }

    func tearDown() {
        lastOfferAction = nil
        teardownGeneration += 1
        isTornDown = true
        notificationGeneration += 1
        adapter?.tearDown()
        adapter = nil
        notificationService = nil
        didStart = false
        offer = nil
        isChecking = false
        pendingNotificationClickBuild = nil
        refresh()
    }

    /// Test seam awaiting all serialized notification work queued so far.
    func waitForNotificationWork() async {
        while true {
            let version = notificationWorkVersion
            let tail = notificationWorkTail
            await tail?.value
            if version == notificationWorkVersion {
                return
            }
        }
    }

    private func requestNotificationAuthorizationIfNeeded() {
        guard let service = notificationService, !isTornDown else { return }
        guard isAvailable, automaticallyChecksForUpdates, updateRemindersEnabled else {
            reconcileNotifications(invalidateAll: !updateRemindersEnabled)
            return
        }
        guard !didRequestNotificationAuthorization else { return }
        didRequestNotificationAuthorization = true
        let teardown = teardownGeneration
        enqueueNotificationWork { [weak self] in
            let current = await service.authorizationStatus()
            guard let self, teardown == self.teardownGeneration, !self.isTornDown else {
                return
            }
            if current == .notDetermined {
                guard self.updateRemindersEnabled,
                    self.adapter?.automaticallyChecksForUpdates == true
                else {
                    self.didRequestNotificationAuthorization = false
                    return
                }
                let result = await service.requestAuthorization()
                guard teardown == self.teardownGeneration, !self.isTornDown else {
                    return
                }
                self.notificationAuthorization = result
            } else {
                self.notificationAuthorization = current
            }
            self.reconcileNotifications(invalidateAll: self.notificationAuthorization != .authorized)
        }
    }

    private func processNotificationClick(build: String) {
        removeNotifications(forBuild: build)
        checkForUpdates()
    }

    private func handle(_ event: UpdateAdapterEvent) {
        switch event {
        case .willHandleUpdate(let newOffer, _):
            offer = newOffer
            isChecking = false
            isUpToDate = false
            lastCheckFailed = false
            skippedDisplayVersion = nil
            reconcileNotifications()
        case .didNotFindUpdate:
            offer = nil
            isChecking = false
            isUpToDate = true
            lastCheckFailed = false
            skippedDisplayVersion = nil
            reconcileNotifications(invalidateAll: true)
        case .didFinishUpdateCheck(let noUpdate, let failed):
            if noUpdate {
                offer = nil
                isUpToDate = true
                reconcileNotifications(invalidateAll: true)
            }
            if failed {
                isUpToDate = false
                lastCheckFailed = true
            } else if !noUpdate {
                lastCheckFailed = false
            }
            isChecking = false
        case .userDidMakeChoice(let choice, let updatedOffer):
            isChecking = false
            switch choice {
            case .skip:
                if offer?.buildVersion == updatedOffer.buildVersion {
                    offer = nil
                }
                skippedDisplayVersion = updatedOffer.displayVersion
                isUpToDate = false
                lastCheckFailed = false
                reconcileNotifications(invalidateAll: true)
            case .install:
                if offer?.buildVersion == updatedOffer.buildVersion {
                    offer = nil
                }
                isUpToDate = false
                lastCheckFailed = false
                reconcileNotifications(invalidateAll: true)
            case .dismiss:
                if offer?.buildVersion == updatedOffer.buildVersion {
                    offer = updatedOffer
                }
                reconcileNotifications()
            }
        case .didReceiveUserAttention(let notifiedOffer):
            removeNotifications(forBuild: notifiedOffer.buildVersion)
        case .willFinishSession:
            isChecking = false
        }
        refresh()
    }

    private func notificationCandidate() -> NotificationCandidate? {
        guard let offer, !offer.userInitiated else { return nil }
        guard updateRemindersEnabled, automaticallyChecksForUpdates else { return nil }
        let identifier = UpdateNotificationPresentation.identifier(forBuild: offer.buildVersion)
        let request: UpdateNotificationRequest?
        if effectiveAutomaticallyDownloadsUpdates && !offer.isReadyToRestart {
            request = nil
        } else {
            request = UpdateNotificationPresentation.request(for: offer)
        }
        return NotificationCandidate(
            buildVersion: offer.buildVersion,
            identifier: identifier,
            request: request
        )
    }

    private func wantsNotification(forBuild build: String) -> Bool {
        notificationCandidate()?.buildVersion == build
    }

    private func reconcileNotifications(invalidateAll: Bool = false) {
        guard notificationService != nil, !isTornDown else { return }
        notificationGeneration += 1
        let generation = notificationGeneration
        retryNotificationOnActivation = false
        enqueueNotificationWork { [weak self] in
            await self?.performReconcile(
                generation: generation, reason: invalidateAll ? .invalidateAll : .stateChange
            )
        }
    }

    private func performReconcile(
        generation: Int,
        reason: ReconciliationReason
    ) async {
        guard generation == notificationGeneration, let service = notificationService else { return }
        let candidate = notificationCandidate()
        let hasOffer = offer != nil
        let authorization = await service.authorizationStatus()
        guard generation == notificationGeneration, !isTornDown else { return }
        if reason == .activation, authorization == notificationAuthorization,
            !retryNotificationOnActivation
        {
            return
        }
        retryNotificationOnActivation = false
        notificationAuthorization = authorization

        let effectiveCandidate = authorization == .authorized ? candidate : nil
        let desiredID = effectiveCandidate?.identifier
        let pending = await service.pendingIdentifiers()
        guard generation == notificationGeneration, !isTornDown else { return }
        let delivered = await service.deliveredIdentifiers()
        guard generation == notificationGeneration, !isTornDown else { return }

        let existingPutIDs = Set(
            (pending + delivered).filter {
                $0.hasPrefix(UpdateNotificationPresentation.identifierPrefix)
            }
        )
        let idsToRemove: Set<String>
        if reason == .invalidateAll || authorization != .authorized {
            idsToRemove = existingPutIDs
        } else if let desiredID {
            idsToRemove = existingPutIDs.subtracting([desiredID])
        } else if hasOffer {
            idsToRemove = existingPutIDs
        } else {
            let installedBuild = Int(installedVersion.buildVersion)
            idsToRemove = Set(
                existingPutIDs.filter { identifier in
                    guard let build = UpdateNotificationPresentation.build(
                        fromIdentifier: identifier
                    ),
                        let buildNumber = Int(build),
                        let installedBuild
                    else {
                        return false
                    }
                    return buildNumber <= installedBuild
                }
            )
        }

        if !idsToRemove.isEmpty {
            let list = Array(idsToRemove)
            await service.removePending(identifiers: list)
            guard generation == notificationGeneration, !isTornDown else { return }
            await service.removeDelivered(identifiers: list)
            guard generation == notificationGeneration, !isTornDown else { return }
        }

        guard let desired = effectiveCandidate, let request = desired.request else { return }
        guard !notificationLedger.notifiedBuilds().contains(desired.buildVersion) else {
            return
        }

        requestOwners[desired.identifier] = generation
        do {
            try await service.add(request)
        } catch {
            if generation == notificationGeneration {
                retryNotificationOnActivation = true
            }
            requestOwners[desired.identifier] = nil
            return
        }
        notificationLedger.markNotified(build: desired.buildVersion)

        // Revalidate after every await, including a successful submission.
        let latestAuthorization = await service.authorizationStatus()
        if generation == notificationGeneration, !isTornDown {
            notificationAuthorization = latestAuthorization
        }
        let stillWanted =
            generation == notificationGeneration
            && !isTornDown
            && latestAuthorization == .authorized
            && wantsNotification(forBuild: desired.buildVersion)
        if !stillWanted, requestOwners[desired.identifier] == generation {
            await service.removePending(identifiers: [desired.identifier])
            await service.removeDelivered(identifiers: [desired.identifier])
            requestOwners[desired.identifier] = nil
        }
    }

    private func removeNotifications(forBuild build: String) {
        guard notificationService != nil, !isTornDown else { return }
        let identifier = UpdateNotificationPresentation.identifier(forBuild: build)
        enqueueNotificationWork { [weak self] in
            guard let self, !self.isTornDown, let service = self.notificationService else {
                return
            }
            await service.removePending(identifiers: [identifier])
            await service.removeDelivered(identifiers: [identifier])
        }
    }

    private func enqueueNotificationWork(
        _ work: @escaping @MainActor () async -> Void
    ) {
        notificationWorkVersion += 1
        let previous = notificationWorkTail
        let task = Task { @MainActor in
            await previous?.value
            await work()
        }
        notificationWorkTail = task
    }
}
#endif
