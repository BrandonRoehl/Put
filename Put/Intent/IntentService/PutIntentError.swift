import Foundation

/// User-facing App Intents errors. Every failure maps to a clear localized message.
enum PutIntentError: Error, Equatable, LocalizedError {
    case registerNotFound(UUID)
    case registerBinNotFound(UUID)
    case registerBinInaccessible(UUID)
    case blankText
    case blankURL
    case relativeURL
    case fileURLNotAllowed
    case invalidURL
    case storageFailure

    var errorDescription: String? {
        switch self {
        case .registerNotFound:
            "The requested Register no longer exists."
        case .registerBinNotFound:
            "The requested Bin no longer exists."
        case .registerBinInaccessible:
            "That Bin is locked. Unlock it in Put before using it from Shortcuts or Siri."
        case .blankText:
            "Text cannot be blank or contain only whitespace."
        case .blankURL:
            "The URL cannot be blank."
        case .relativeURL:
            "The URL must be an absolute URL with a scheme, such as https://example.com."
        case .fileURLNotAllowed:
            "File URLs cannot be saved as Link Registers."
        case .invalidURL:
            "The URL is not valid. Enter an absolute URL with a scheme."
        case .storageFailure:
            "Put could not access its library. Please try again."
        }
    }
}
