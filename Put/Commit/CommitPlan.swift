import Foundation

/// Presentation and timing instructions for a Liquid Glass toast.
struct ToastSpec: Equatable, Sendable {
    var message: String
    var keycap: String?
    var fadeIn: Double
    var hold: Double
    var fadeOut: Double

    static let copyOnlyMessage = "Snippet put on system clipboard"
    static let copyOnly = ToastSpec(
        message: copyOnlyMessage,
        keycap: "⌘V",
        fadeIn: 0.15,
        hold: 2.0,
        fadeOut: 0.3
    )

    static func notice(message: String) -> ToastSpec {
        ToastSpec(message: message, keycap: nil, fadeIn: 0.15, hold: 2.0, fadeOut: 0.3)
    }

    var totalDuration: Double {
        fadeIn + hold + fadeOut
    }

    var accessibilityAnnouncement: String {
        if keycap == "⌘V" {
            return message + ". Press Command V to paste."
        }
        return message
    }
}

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

struct CommitOutcome: Equatable, Sendable {
    var plan: CommitPlan
    var changeCount: Int
}

@MainActor
protocol ToastPresenting: AnyObject {
    func show(_ spec: ToastSpec)
}

/// Executes a commit write, records the exact resulting change count, and presents toast specs.
@MainActor
final class CommitExecutor {
    private let pasteboard: any PasteboardAdapter
    private let toastPresenter: any ToastPresenting
    private let recordOwnWrite: (Int) -> Void
    private let soundPlayer: (any SoundPlaying)?

    init(
        pasteboard: any PasteboardAdapter,
        toastPresenter: any ToastPresenting,
        recordOwnWrite: @escaping (Int) -> Void,
        soundPlayer: (any SoundPlaying)? = nil
    ) {
        self.pasteboard = pasteboard
        self.toastPresenter = toastPresenter
        self.recordOwnWrite = recordOwnWrite
        self.soundPlayer = soundPlayer
    }

    /// Writes the planned payload and records its exact change count without presenting a toast.
    @discardableResult
    func write(
        _ plan: CommitPlan,
        beforeCompletion: (() -> Void)? = nil
    ) throws -> CommitOutcome {
        let changeCount = try pasteboard.write(plan.pasteboardSnapshot)
        recordOwnWrite(changeCount)
        soundPlayer?.playCommitSound()
        beforeCompletion?()
        return CommitOutcome(plan: plan, changeCount: changeCount)
    }

    func show(_ spec: ToastSpec) {
        toastPresenter.show(spec)
    }

    /// Writes and presents the copy-only toast; Direct Paste commits present no toast here.
    @discardableResult
    func execute(
        _ plan: CommitPlan,
        beforeToast: (() -> Void)? = nil
    ) throws -> CommitOutcome {
        let outcome = try write(plan, beforeCompletion: beforeToast)
        if case .copyOnly(let toast) = plan.action {
            toastPresenter.show(toast)
        }
        return outcome
    }
}
