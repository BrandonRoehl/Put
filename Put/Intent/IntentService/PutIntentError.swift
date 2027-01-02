import Foundation

/// User-facing App Intents errors. Every failure maps to a clear localized message
/// exposed through `CustomLocalizedStringResourceConvertible` for Shortcuts and Siri.
enum PutIntentError: Error, Equatable, LocalizedError,
	CustomLocalizedStringResourceConvertible
{
	case registerNotFound(UUID)
	case registerBinNotFound(UUID)
	case registerBinInaccessible(UUID)
	case registerTooLarge
	case blankText
	case blankURL
	case relativeURL
	case fileURLNotAllowed
	case invalidURL
	case storageFailure

	var localizedStringResource: LocalizedStringResource {
		switch self {
		case .registerNotFound:
			"The requested Register no longer exists."
		case .registerBinNotFound:
			"The requested Register Bin no longer exists."
		case .registerBinInaccessible:
			"That Register Bin is locked. Choose another accessible Register Bin. An overlay Session unlock does not grant Shortcuts or Siri access."
		case .registerTooLarge:
			"That Register exceeds the storage limit. Try shorter text or a shorter link."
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

	var errorDescription: String? {
		String(localized: localizedStringResource)
	}
}
