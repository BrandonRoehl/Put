import Foundation

/// Explicit outcome for clearing Clipboard History, distinguishing empty success from failure.
enum ClearClipboardHistoryOutcome: Equatable, Sendable {
	case cleared(Int)
	case failed
}
