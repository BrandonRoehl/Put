import Foundation

nonisolated enum CommitAction: Equatable, Sendable {
    case copyOnly(ToastSpec)
    case directPaste
}

/// Pure plan for committing a Register back to the system pasteboard.
nonisolated struct CommitPlan: Equatable, Sendable {
    var registerID: UUID
    var pasteboardSnapshot: PasteboardSnapshot
    var isPlainTextOnly: Bool
    var action: CommitAction
    var backgroundCapturePaused: Bool = false

    var toast: ToastSpec? {
        if case .copyOnly(let spec) = action {
            return spec
        }
        return nil
    }
}

/// Immutable inputs for off-MainActor commit-plan preparation.
///
/// `resolveTrackedFiles` is the temporary explicit MainActor resolution hop for
/// tracked file references until #70 introduces a nonisolated Sendable
/// file-resolution seam.
nonisolated struct CommitPlanRequest: Sendable {
    var register: RegisterSnapshot
    var plainTextOnly: Bool
    var backgroundCapturePaused: Bool
    var resolveTrackedFiles: (@MainActor @Sendable () async -> PasteboardSnapshot?)?

    init(
        register: RegisterSnapshot,
        plainTextOnly: Bool = false,
        backgroundCapturePaused: Bool = false,
        resolveTrackedFiles: (@MainActor @Sendable () async -> PasteboardSnapshot?)? = nil
    ) {
        self.register = register
        self.plainTextOnly = plainTextOnly
        self.backgroundCapturePaused = backgroundCapturePaused
        self.resolveTrackedFiles = resolveTrackedFiles
    }
}

/// Nonisolated asynchronous seam for pure commit-plan preparation.
nonisolated protocol CommitPlanning: Sendable {
    @concurrent
    func prepare(_ request: CommitPlanRequest) async -> CommitPlan?
}

/// Pure plan preparation that does not touch the pasteboard or UI.
nonisolated struct CommitPlanner: CommitPlanning {
    @concurrent
    func prepare(_ request: CommitPlanRequest) async -> CommitPlan? {
        if Task.isCancelled { return nil }
        let register = request.register
        let storedSnapshot = register.capturedSnapshot.flatMap { $0.isEmpty ? nil : $0 }
        let fullSnapshot: PasteboardSnapshot
        if let storedSnapshot {
            let hasTrackedFiles = !(register.localMetadata?.files.isEmpty ?? true)
            if hasTrackedFiles {
                guard let resolveTrackedFiles = request.resolveTrackedFiles else {
                    return nil
                }
                if Task.isCancelled { return nil }
                guard let resolved = await resolveTrackedFiles(), !resolved.isEmpty else {
                    return nil
                }
                if Task.isCancelled { return nil }
                fullSnapshot = resolved
            } else {
                fullSnapshot = storedSnapshot
            }
        } else if let text = register.text {
            fullSnapshot = .plainText(text)
        } else {
            return nil
        }

        var snapshot = fullSnapshot
        var appliedPlainText = false
        if request.plainTextOnly {
            if storedSnapshot != nil {
                if let projection = fullSnapshot.plainTextProjection {
                    snapshot = .plainText(projection)
                    appliedPlainText = true
                }
            } else if let text = register.text {
                snapshot = .plainText(text)
                appliedPlainText = true
            }
        }
        return CommitPlan(
            registerID: register.id,
            pasteboardSnapshot: snapshot,
            isPlainTextOnly: appliedPlainText,
            action: .copyOnly(.copyOnly),
            backgroundCapturePaused: request.backgroundCapturePaused
        )
    }

    static func action(for availability: DirectPasteAvailability) -> CommitAction {
        availability.allowsDirectPaste ? .directPaste : .copyOnly(.copyOnly)
    }

    @MainActor
    static func request(
        for register: RegisterSnapshot,
        plainTextOnly: Bool = false,
        fileReferences: (any FileReferenceServicing)? = nil,
        backgroundCapturePaused: Bool = false
    ) -> CommitPlanRequest {
        let resolver: (@MainActor @Sendable () async -> PasteboardSnapshot?)? =
            fileReferences.map { service in
                { @MainActor in service.resolvedSnapshot(for: register) }
            }
        return CommitPlanRequest(
            register: register,
            plainTextOnly: plainTextOnly,
            backgroundCapturePaused: backgroundCapturePaused,
            resolveTrackedFiles: resolver
        )
    }

    /// Convenience seam for plan-equivalence fixtures; availability and final
    /// action selection remain on MainActor.
    @MainActor
    static func plan(
        for register: RegisterSnapshot,
        plainTextOnly: Bool = false,
        fileReferences: (any FileReferenceServicing)? = nil,
        directPaste: DirectPasteAvailability = .unavailable,
        backgroundCapturePaused: Bool = false
    ) async -> CommitPlan? {
        let request = request(
            for: register,
            plainTextOnly: plainTextOnly,
            fileReferences: fileReferences,
            backgroundCapturePaused: backgroundCapturePaused
        )
        guard var plan = await CommitPlanner().prepare(request) else { return nil }
        plan.action = action(for: directPaste)
        return plan
    }
}
