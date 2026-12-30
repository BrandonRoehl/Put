import Foundation
@preconcurrency import LocalAuthentication

/// Whether device-owner authentication can be presented on this Mac.
nonisolated enum RegisterBinUnlockAvailability: Equatable, Sendable {
    case available
    case unavailable(reason: String)

    var isAvailable: Bool {
        if case .available = self { return true }
        return false
    }

    var unavailableReason: String? {
        guard case .unavailable(let reason) = self else { return nil }
        return reason
    }
}

/// Result of a device-owner authentication attempt.
nonisolated enum RegisterBinUnlockOutcome: Equatable, Sendable {
    case unlocked
    case cancelled
    case failed(String)
    case unavailable(String)
}

/// Injectable authentication seam for locking and unlocking RegisterBins.
@MainActor
protocol RegisterBinUnlockProviding: AnyObject {
    func availability() -> RegisterBinUnlockAvailability
    func authenticate(reason: String) async -> RegisterBinUnlockOutcome
}

/// System LocalAuthentication implementation using device-owner authentication
/// (Touch ID/biometrics with Mac login password fallback).
@MainActor
final class SystemRegisterBinUnlockProvider: RegisterBinUnlockProviding {
    func availability() -> RegisterBinUnlockAvailability {
        let context = LAContext()
        var error: NSError?
        if context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) {
            return .available
        }
        return .unavailable(reason: Self.explanation(for: error))
    }

    func authenticate(reason: String) async -> RegisterBinUnlockOutcome {
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            return .unavailable(Self.explanation(for: error))
        }
        let gate = UnlockPromptGate()
        return await withTaskCancellationHandler {
            await withCheckedContinuation {
                (continuation: CheckedContinuation<RegisterBinUnlockOutcome, Never>) in
                gate.install(continuation)
                if Task.isCancelled {
                    context.invalidate()
                    gate.resolve(.cancelled)
                    return
                }
                context.evaluatePolicy(
                    .deviceOwnerAuthentication,
                    localizedReason: reason
                ) { success, evaluationError in
                    if success {
                        gate.resolve(.unlocked)
                    } else {
                        gate.resolve(Self.outcome(for: evaluationError))
                    }
                }
            }
        } onCancel: {
            context.invalidate()
            gate.resolve(.cancelled)
        }
    }

    nonisolated private static func laCode(for error: Error?) -> LAError.Code? {
        guard let error else { return nil }
        let nsError = error as NSError
        guard nsError.domain == "com.apple.LocalAuthentication" else { return nil }
        return LAError.Code(rawValue: nsError.code)
    }

    nonisolated private static func outcome(for error: Error?) -> RegisterBinUnlockOutcome {
        guard let code = laCode(for: error) else {
            return .failed("Authentication failed.")
        }
        switch code {
        case .userCancel, .systemCancel, .appCancel:
            return .cancelled
        case .authenticationFailed, .userFallback, .biometryLockout:
            return .failed(explanation(for: code))
        case .biometryNotAvailable, .biometryNotEnrolled, .passcodeNotSet, .notInteractive:
            return .unavailable(explanation(for: code))
        default:
            return .failed("Authentication failed.")
        }
    }

    nonisolated private static func explanation(for error: NSError?) -> String {
        explanation(for: laCode(for: error))
    }

    nonisolated private static func explanation(for code: LAError.Code?) -> String {
        guard let code else {
            return "Device-owner authentication is unavailable on this Mac."
        }
        switch code {
        case .biometryNotAvailable:
            return
                "Touch ID is not available on this Mac. Set up Touch ID or a Mac login password to lock Bins."
        case .biometryNotEnrolled:
            return
                "Touch ID is not set up on this Mac. Set up Touch ID or use your Mac password in System Settings."
        case .biometryLockout:
            return "Touch ID is locked. Unlock your Mac with your password to try again."
        case .passcodeNotSet:
            return "A Mac login password or Touch ID is required to lock Bins."
        case .notInteractive:
            return "Device-owner authentication requires an active session."
        case .authenticationFailed:
            return "Authentication failed."
        default:
            return "Device-owner authentication is unavailable on this Mac."
        }
    }
}

/// Thread-safe once-only gate for the LocalAuthentication callback and task cancellation.
/// `@unchecked Sendable` invariant: `NSLock` guards `continuation`, `outcome`, and `isResolved`.
private nonisolated final class UnlockPromptGate: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<RegisterBinUnlockOutcome, Never>?
    private var outcome: RegisterBinUnlockOutcome?
    private var isResolved = false

    func install(_ continuation: CheckedContinuation<RegisterBinUnlockOutcome, Never>) {
        lock.lock()
        if isResolved {
            let resolvedOutcome = outcome ?? .cancelled
            lock.unlock()
            continuation.resume(returning: resolvedOutcome)
            return
        }
        self.continuation = continuation
        lock.unlock()
    }

    func resolve(_ outcome: RegisterBinUnlockOutcome) {
        lock.lock()
        guard !isResolved else {
            lock.unlock()
            return
        }
        isResolved = true
        self.outcome = outcome
        let continuation = continuation
        self.continuation = nil
        lock.unlock()
        continuation?.resume(returning: outcome)
    }
}
