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
    var pasteImagesAsFiles: Bool
    var imageExporter: (any ImageFileExporting)?

    init(
        register: RegisterSnapshot,
        plainTextOnly: Bool = false,
        backgroundCapturePaused: Bool = false,
        fileResolver: (any CommitFileResolving)? = nil,
        pasteImagesAsFiles: Bool = false,
        imageExporter: (any ImageFileExporting)? = nil
    ) {
        self.register = register
        self.plainTextOnly = plainTextOnly
        self.backgroundCapturePaused = backgroundCapturePaused
        self.fileResolver = fileResolver
        self.pasteImagesAsFiles = pasteImagesAsFiles
        self.imageExporter = imageExporter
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
        if register.kind == .image,
            request.pasteImagesAsFiles,
            !appliedPlainText,
            let exporter = request.imageExporter
        {
            if Task.isCancelled { return nil }
            do {
                let exported = try await exporter.exportImageFiles(for: register)
                if Task.isCancelled { return nil }
                if !exported.isEmpty {
                    snapshot = Self.appendingImageExportFileURLs(exported, to: snapshot)
                }
            } catch is CancellationError {
                return nil
            } catch {
                if Task.isCancelled { return nil }
                // Export failure falls back to the unmodified snapshot.
            }
        }
        return CommitPlan(
            registerID: register.id,
            pasteboardSnapshot: snapshot,
            isPlainTextOnly: appliedPlainText,
            action: .copyOnly(ToastSpec.copyOnly(for: register)),
            backgroundCapturePaused: request.backgroundCapturePaused
        )
    }

    /// Appends one `public.file-url` representation per exported image item,
    /// preserving item order and all original representations.
    static func appendingImageExportFileURLs(
        _ exported: [Int: URL],
        to snapshot: PasteboardSnapshot
    ) -> PasteboardSnapshot {
        guard !exported.isEmpty else { return snapshot }
        var updated = snapshot
        for (itemIndex, url) in exported.sorted(by: { $0.key < $1.key }) {
            guard updated.items.indices.contains(itemIndex),
                url.isFileURL,
                updated.items[itemIndex].containsImageRepresentation
            else {
                continue
            }
            updated.items[itemIndex].representations.append(
                PasteboardRepresentationSnapshot(
                    type: PasteboardTypeName.fileURL,
                    data: Data(url.absoluteString.utf8)
                )
            )
        }
        return updated
    }

    static func action(
        for availability: DirectPasteAvailability,
        register: RegisterSnapshot
    ) -> CommitAction {
        availability.allowsDirectPaste
            ? .directPaste
            : .copyOnly(ToastSpec.copyOnly(for: register))
    }

    @MainActor
    static func request(
        for register: RegisterSnapshot,
        plainTextOnly: Bool = false,
        fileReferences: (any CommitFileResolving)? = nil,
        backgroundCapturePaused: Bool = false,
        pasteImagesAsFiles: Bool = false,
        imageExporter: (any ImageFileExporting)? = nil
    ) -> CommitPlanRequest {
        CommitPlanRequest(
            register: register,
            plainTextOnly: plainTextOnly,
            backgroundCapturePaused: backgroundCapturePaused,
            fileResolver: fileReferences,
            pasteImagesAsFiles: pasteImagesAsFiles,
            imageExporter: imageExporter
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
        backgroundCapturePaused: Bool = false,
        pasteImagesAsFiles: Bool = false,
        imageExporter: (any ImageFileExporting)? = nil
    ) async -> CommitPlan? {
        let request = request(
            for: register,
            plainTextOnly: plainTextOnly,
            fileReferences: fileReferences,
            backgroundCapturePaused: backgroundCapturePaused,
            pasteImagesAsFiles: pasteImagesAsFiles,
            imageExporter: imageExporter
        )
        guard var plan = await CommitPlanner().prepare(request) else { return nil }
        plan.action = action(for: directPaste, register: register)
        return plan
    }
}
