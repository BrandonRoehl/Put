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
