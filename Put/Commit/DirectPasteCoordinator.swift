import AppKit
import Foundation

/// Coordinates Direct Paste planning, Accessibility prompting, activation waits, and fallback.
final class DirectPasteCoordinator {
    let isSupported: Bool
    private let commitExecutor: CommitExecutor
    private let store: (any PutStore)?
    private let accessibility: any AccessibilityTrustProviding
    private let pasteKeystroke: any PasteKeystrokePosting
    private let activationWaiter: any DirectPasteActivationWaiting
    private let openSettingsHandler: () -> Void
    private var fallbackEnabled = DirectPasteSettings.defaultEnabled
    private var didRequestAccessibilityPrompt = false
    private var actionGeneration = 0
    private var activationTask: Task<Void, Never>?

    init(
        commitExecutor: CommitExecutor,
        store: (any PutStore)? = nil,
        isSupported: Bool? = nil,
        accessibility: (any AccessibilityTrustProviding)? = nil,
        pasteKeystroke: (any PasteKeystrokePosting)? = nil,
        activationWaiter: (any DirectPasteActivationWaiting)? = nil,
        clock: (any ClipboardClock)? = nil,
        openSystemSettings: (() -> Void)? = nil
    ) {
        self.commitExecutor = commitExecutor
        self.store = store
        self.isSupported = isSupported ?? DirectPasteSupport.isSupported
        self.accessibility = accessibility ?? SystemAccessibilityTrustProvider()
        self.pasteKeystroke = pasteKeystroke ?? SystemPasteKeystrokePoster()
        self.activationWaiter =
            activationWaiter
            ?? DirectPasteActivationWaiter(
                clock: clock ?? SystemClipboardClock()
            )
        self.openSettingsHandler =
            openSystemSettings ?? {
                NSWorkspace.shared.open(DirectPasteSettings.accessibilitySettingsURL)
            }
    }

    /// Copy-only coordinator used when no Direct Paste wiring was supplied.
    static func clipboardOnly(executor: CommitExecutor) -> DirectPasteCoordinator {
        DirectPasteCoordinator(
            commitExecutor: executor,
            isSupported: false,
            accessibility: DisabledAccessibilityTrustProvider(),
            pasteKeystroke: DisabledPasteKeystrokePoster()
        )
    }

    /// Settings/status snapshot for the General tab (#10). Never prompts and skips checks when off.
    func status() -> DirectPasteStatus {
        guard isSupported else { return .unsupported }
        guard currentEnabled() else {
            return DirectPasteStatus(
                isSupported: true,
                isEnabled: false,
                isAccessibilityGranted: false
            )
        }
        return DirectPasteStatus(
            isSupported: true,
            isEnabled: true,
            isAccessibilityGranted: accessibility.isTrusted()
        )
    }

    func settings() -> DirectPasteSettings {
        DirectPasteSettings(status: status())
    }

    /// Persists the device-local toggle; turning ON immediately requests Accessibility.
    func setEnabled(_ enabled: Bool) throws {
        guard isSupported else { return }
        try persistEnabled(enabled)
        if enabled {
            didRequestAccessibilityPrompt = true
            _ = accessibility.requestPrompt()
        }
    }

    /// Hook for the General tab's Open System Settings button (#10).
    func openSystemSettings() {
        guard isSupported else { return }
        openSettingsHandler()
    }

    func cancelPendingCommit() {
        actionGeneration &+= 1
        activationTask?.cancel()
        activationTask = nil
    }

    /// Plans and executes a commit. Returns a task awaiting the activation wait for Direct Paste.
    @discardableResult
    func commit(
        _ register: RegisterSnapshot,
        plainTextOnly: Bool,
        fileReferences: (any FileReferenceServicing)?,
        previousApp: PreviousAppTarget?,
        beforeCompletion: @escaping () -> Void,
        backgroundCapturePaused: Bool = false
    ) -> Task<Void, Never>? {
        actionGeneration &+= 1
        let generation = actionGeneration
        activationTask?.cancel()
        activationTask = nil
        guard
            var plan = CommitPlanner.plan(
                for: register,
                plainTextOnly: plainTextOnly,
                fileReferences: fileReferences,
                backgroundCapturePaused: backgroundCapturePaused
            )
        else {
            return nil
        }
        let availability = currentAvailability(allowingPrompt: true)
        plan.action = CommitPlanner.action(for: availability)

        switch plan.action {
        case .copyOnly:
            executeCopyOnly(plan, previousApp: previousApp, beforeCompletion: beforeCompletion)
            return nil
        case .directPaste:
            return executeDirectPaste(
                plan,
                previousApp: previousApp,
                beforeCompletion: beforeCompletion,
                generation: generation
            )
        }
    }

    private func executeCopyOnly(
        _ plan: CommitPlan,
        previousApp: PreviousAppTarget?,
        beforeCompletion: @escaping () -> Void
    ) {
        do {
            try commitExecutor.execute(plan) {
                beforeCompletion()
                previousApp?.activator.activate()
            }
        } catch {
            // Writing failed; leave the overlay open so the user can retry.
        }
    }

    private func executeDirectPaste(
        _ plan: CommitPlan,
        previousApp: PreviousAppTarget?,
        beforeCompletion: @escaping () -> Void,
        generation: Int
    ) -> Task<Void, Never>? {
        var activationSucceeded = false
        do {
            try commitExecutor.write(plan) {
                beforeCompletion()
                activationSucceeded = previousApp?.activator.activate() ?? false
            }
        } catch {
            return nil
        }
        guard activationSucceeded, let previousApp else {
            guard isCurrent(generation) else { return nil }
            commitExecutor.show(.copyOnly)
            return nil
        }
        let task = Task { [weak self] in
            guard let self else { return }
            defer {
                if self.isCurrent(generation) {
                    self.activationTask = nil
                }
            }
            guard !Task.isCancelled, self.isCurrent(generation) else { return }
            let becameFrontmost = await self.activationWaiter.wait(for: previousApp.frontmost)
            guard !Task.isCancelled, self.isCurrent(generation) else { return }
            guard becameFrontmost else {
                self.commitExecutor.show(.copyOnly)
                return
            }
            guard !Task.isCancelled, self.isCurrent(generation) else { return }
            if !self.pasteKeystroke.postCommandV() {
                guard !Task.isCancelled, self.isCurrent(generation) else { return }
                self.commitExecutor.show(.copyOnly)
            }
        }
        if isCurrent(generation) {
            activationTask = task
        } else {
            task.cancel()
        }
        return task
    }

    private func isCurrent(_ generation: Int) -> Bool {
        generation == actionGeneration
    }

    private func currentAvailability(allowingPrompt: Bool) -> DirectPasteAvailability {
        guard isSupported else { return .unavailable }
        guard currentEnabled() else {
            return DirectPasteAvailability(
                isSupported: true,
                isEnabled: false,
                isAccessibilityGranted: false
            )
        }
        var granted = accessibility.isTrusted()
        if !granted, allowingPrompt, !didRequestAccessibilityPrompt {
            didRequestAccessibilityPrompt = true
            granted = accessibility.requestPrompt()
        }
        return DirectPasteAvailability(
            isSupported: true,
            isEnabled: true,
            isAccessibilityGranted: granted
        )
    }

    private func currentEnabled() -> Bool {
        guard let store else { return fallbackEnabled }
        return (try? store.directPasteEnabled()) ?? DirectPasteSettings.defaultEnabled
    }

    private func persistEnabled(_ enabled: Bool) throws {
        if let store {
            try store.setDirectPasteEnabled(enabled)
        } else {
            fallbackEnabled = enabled
        }
    }
}
