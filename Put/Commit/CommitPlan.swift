import Foundation

enum CommitAction: Equatable, Sendable {
    case copyOnly(ToastSpec)
    case directPaste
}

/// Pure plan for committing a Register back to the system pasteboard.
struct CommitPlan: Equatable, Sendable {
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

/// Plans commits without touching the pasteboard or UI.
enum CommitPlanner {
    static func action(for availability: DirectPasteAvailability) -> CommitAction {
        availability.allowsDirectPaste ? .directPaste : .copyOnly(.copyOnly)
    }

    static func plan(
        for register: RegisterSnapshot,
        plainTextOnly: Bool = false,
        fileReferences: (any FileReferenceServicing)? = nil,
        directPaste: DirectPasteAvailability = .unavailable,
        backgroundCapturePaused: Bool = false
    ) -> CommitPlan? {
        let storedSnapshot = register.capturedSnapshot.flatMap { $0.isEmpty ? nil : $0 }
        let fullSnapshot: PasteboardSnapshot
        if let storedSnapshot {
            let hasTrackedFiles = !(register.localMetadata?.files.isEmpty ?? true)
            if hasTrackedFiles {
                guard let fileReferences,
                    let resolved = fileReferences.resolvedSnapshot(for: register),
                    !resolved.isEmpty
                else {
                    return nil
                }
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
        if plainTextOnly {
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
            action: action(for: directPaste),
            backgroundCapturePaused: backgroundCapturePaused
        )
    }
}
