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
/// Tracked file references resolve through the narrow nonisolated, Sendable
/// `CommitFileResolving` interface rather than the MainActor file service.
nonisolated struct CommitPlanRequest: Sendable {
    var register: RegisterSnapshot
    var plainTextOnly: Bool
    var backgroundCapturePaused: Bool
    var fileResolver: (any CommitFileResolving)?

    init(
        register: RegisterSnapshot,
        plainTextOnly: Bool = false,
        backgroundCapturePaused: Bool = false,
        fileResolver: (any CommitFileResolving)? = nil
    ) {
        self.register = register
        self.plainTextOnly = plainTextOnly
        self.backgroundCapturePaused = backgroundCapturePaused
        self.fileResolver = fileResolver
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
                guard let fileResolver = request.fileResolver else {
                    return nil
                }
                if Task.isCancelled { return nil }
                guard let resolved = await fileResolver.resolvedCommitSnapshot(for: register),
                    !resolved.isEmpty
                else {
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
        fileReferences: (any CommitFileResolving)? = nil,
        backgroundCapturePaused: Bool = false
    ) -> CommitPlanRequest {
        CommitPlanRequest(
            register: register,
            plainTextOnly: plainTextOnly,
            backgroundCapturePaused: backgroundCapturePaused,
            fileResolver: fileReferences
        )
    }

    /// Convenience seam for plan-equivalence fixtures; availability and final
    /// action selection remain on MainActor.
    @MainActor
    static func plan(
        for register: RegisterSnapshot,
        plainTextOnly: Bool = false,
        fileReferences: (any CommitFileResolving)? = nil,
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
