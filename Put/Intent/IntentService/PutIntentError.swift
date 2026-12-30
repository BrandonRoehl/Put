import Foundation

/// User-facing App Intents errors. Every failure maps to a clear localized message.
enum PutIntentError: Error, Equatable, LocalizedError {
    case registerNotFound(UUID)
    case putboardNotFound(UUID)
    case putboardInaccessible(UUID)
    case storageFailure

    var errorDescription: String? {
        switch self {
        case .registerNotFound:
            "The requested Register no longer exists."
        case .putboardNotFound:
            "The requested Putboard no longer exists."
        case .putboardInaccessible:
            "That Putboard is locked. Unlock it in Put before using it from Shortcuts or Siri."
        case .storageFailure:
            "Put could not access its library. Please try again."
        }
    }
}
