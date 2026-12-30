import AppKit
import Foundation

/// Coordinates Direct Paste planning, Accessibility prompting, activation waits, and fallback.
final class DirectPasteCoordinator {
    let isSupported: Bool
    private let commitExecutor: CommitExecutor
    private let commitPlanner: any CommitPlanning
    private let store: (any PutStore)?
    private let imageExporter: (any ImageFileExporting)?
    private let accessibility: any AccessibilityTrustProviding
    private let pasteKeystroke: any PasteKeystrokePosting
    private let activationWaiter: any DirectPasteActivationWaiting
    private let openSettingsHandler: () -> Void
    private var fallbackEnabled = DirectPasteSettings.defaultEnabled
    private var didRequestAccessibilityPrompt = false
    private var actionGeneration = 0
    private var actionTask: Task<Void, Never>?

    init(
        commitExecutor: CommitExecutor,
        commitPlanner: (any CommitPlanning)? = nil,
        store: (any PutStore)? = nil,
        imageExporter: (any ImageFileExporting)? = nil,
        isSupported: Bool? = nil,
        accessibility: (any AccessibilityTrustProviding)? = nil,
        pasteKeystroke: (any PasteKeystrokePosting)? = nil,
        activationWaiter: (any DirectPasteActivationWaiting)? = nil,
        clock: (any ClipboardClock)? = nil,
        openSystemSettings: (() -> Void)? = nil
    ) {
        self.commitExecutor = commitExecutor
        self.commitPlanner = commitPlanner ?? CommitPlanner()
        self.store = store
        self.imageExporter = imageExporter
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
        actionTask?.cancel()
        actionTask = nil
    }

    /// Plans and executes a commit. Returns a task covering preparation and any activation wait.
    @discardableResult
    func commit(
        _ register: RegisterSnapshot,
        plainTextOnly: Bool,
        fileReferences: (any CommitFileResolving)?,
        previousApp: PreviousAppTarget?,
        beforeCompletion: @escaping () -> Void,
        backgroundCapturePaused: Bool = false
    ) -> Task<Void, Never> {
        actionGeneration &+= 1
        let generation = actionGeneration
        actionTask?.cancel()
        actionTask = nil
        let pasteImagesAsFiles: Bool
        if let store {
            pasteImagesAsFiles =
                (try? store.pasteImagesAsFiles()) ?? GeneralSettingDefaults.pasteImagesAsFiles
        } else {
            pasteImagesAsFiles = GeneralSettingDefaults.pasteImagesAsFiles
        }
        let request = CommitPlanner.request(
            for: register,
            plainTextOnly: plainTextOnly,
            fileReferences: fileReferences,
            backgroundCapturePaused: backgroundCapturePaused,
            pasteImagesAsFiles: pasteImagesAsFiles,
            imageExporter: imageExporter
        )
        let task = Task { [weak self] in
            guard let self else { return }
            defer {
                if self.isCurrent(generation) {
                    self.actionTask = nil
                }
            }
            await self.performCommit(
                request,
                previousApp: previousApp,
                beforeCompletion: beforeCompletion,
                generation: generation
            )
        }
        if isCurrent(generation) {
            actionTask = task
        } else {
            task.cancel()
        }
        return task
    }

    private func performCommit(
        _ request: CommitPlanRequest,
        previousApp: PreviousAppTarget?,
        beforeCompletion: @escaping () -> Void,
        generation: Int
    ) async {
        guard !Task.isCancelled, isCurrent(generation) else { return }
        guard let preparedPlan = await commitPlanner.prepare(request) else { return }
        guard !Task.isCancelled, isCurrent(generation) else { return }

        let availability = currentAvailability(allowingPrompt: true)
        guard !Task.isCancelled, isCurrent(generation) else { return }
        var plan = preparedPlan
        plan.action = CommitPlanner.action(for: availability, register: request.register)

        switch plan.action {
        case .copyOnly:
            executeCopyOnly(
                plan,
                previousApp: previousApp,
                beforeCompletion: beforeCompletion,
                generation: generation
            )
        case .directPaste:
            await executeDirectPaste(
                plan,
                register: request.register,
                previousApp: previousApp,
                beforeCompletion: beforeCompletion,
                generation: generation
            )
        }
    }

    private func executeCopyOnly(
        _ plan: CommitPlan,
        previousApp: PreviousAppTarget?,
        beforeCompletion: @escaping () -> Void,
        generation: Int
    ) {
        guard !Task.isCancelled, isCurrent(generation) else { return }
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
        register: RegisterSnapshot,
        previousApp: PreviousAppTarget?,
        beforeCompletion: @escaping () -> Void,
        generation: Int
    ) async {
        guard !Task.isCancelled, isCurrent(generation) else { return }
        var activationSucceeded = false
        do {
            try commitExecutor.write(plan) {
                beforeCompletion()
                activationSucceeded = previousApp?.activator.activate() ?? false
            }
        } catch {
            return
        }
        guard !Task.isCancelled, isCurrent(generation) else { return }
        guard activationSucceeded, let previousApp else {
            guard !Task.isCancelled, isCurrent(generation) else { return }
            commitExecutor.show(.copyOnly(for: register))
            return
        }
        let becameFrontmost = await activationWaiter.wait(for: previousApp.frontmost)
        guard !Task.isCancelled, isCurrent(generation) else { return }
        guard becameFrontmost else {
            commitExecutor.show(.copyOnly(for: register))
            return
        }
        guard !Task.isCancelled, isCurrent(generation) else { return }
        if !pasteKeystroke.postCommandV() {
            guard !Task.isCancelled, isCurrent(generation) else { return }
            commitExecutor.show(.copyOnly(for: register))
            return
        }
        guard !Task.isCancelled, isCurrent(generation) else { return }
        commitExecutor.show(.directPaste(for: register))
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
