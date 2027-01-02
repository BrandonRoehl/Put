import Foundation
import Observation

/// MainActor owner for the MCP port draft, revisions, and pending submissions.
@Observable
@MainActor
final class MCPSettingsPortEditor {
	@ObservationIgnored let model: MCPSettingsModel
	var draft: String
	private(set) var revision = 0

	@ObservationIgnored private var handledRevision = 0
	@ObservationIgnored private var syncedPort: Int
	@ObservationIgnored private var pendingToken = 0
	@ObservationIgnored private var pendingTask: Task<Void, Never>?

	init(model: MCPSettingsModel) {
		self.model = model
		self.draft = String(model.port)
		self.syncedPort = model.port
	}

	var stepperAccessibilityValue: String {
		validDraftPort.map(String.init) ?? String(model.port)
	}

	private var validDraftPort: Int? {
		let trimmed = draft.trimmingCharacters(in: .whitespacesAndNewlines)
		guard let value = Int(trimmed), MCPPortRules.isValid(value) else {
			return nil
		}
		return value
	}

	func setDraft(_ text: String) {
		guard text != draft else { return }
		draft = text
		revision += 1
	}

	/// Return submits the current revision; blur for that same revision coalesces.
	@discardableResult
	func submit() -> Task<Void, Never>? {
		startSubmission(revision: revision, text: draft)
	}

	@discardableResult
	func endEditing() -> Task<Void, Never>? {
		guard handledRevision != revision else { return nil }
		return startSubmission(revision: revision, text: draft)
	}

	/// Stepper edits derive from the latest valid draft, falling back to the
	/// effective port when the draft is invalid.
	@discardableResult
	func step(by delta: Int) -> Task<Void, Never>? {
		let base = validDraftPort ?? model.port
		let target = base + delta
		draft = String(target)
		revision += 1
		return startSubmission(revision: revision, text: draft)
	}

	/// Keeps a newer edit when an older restart completes or rollback changes port.
	func modelPortChanged() {
		let newPort = model.port
		guard newPort != syncedPort else { return }
		let oldPort = syncedPort
		syncedPort = newPort
		guard revision == handledRevision, draft == String(oldPort) else {
			return
		}
		draft = String(newPort)
		revision += 1
		handledRevision = revision
	}

	/// Drops pending UI writes when the field is disabled or dismissed.
	func invalidatePendingUpdates() {
		pendingToken += 1
		pendingTask?.cancel()
		pendingTask = nil
		if model.isEnabled && handledRevision == revision {
			draft = String(model.port)
			syncedPort = model.port
		}
	}

	@discardableResult
	private func startSubmission(
		revision submittedRevision: Int,
		text: String
	) -> Task<Void, Never>? {
		guard handledRevision != submittedRevision else { return nil }
		handledRevision = submittedRevision
		pendingToken += 1
		let token = pendingToken
		pendingTask?.cancel()
		let model = self.model
		let startedEnabled = model.isEnabled
		let task = Task { @MainActor [weak self] in
			guard !Task.isCancelled else { return }
			_ = await model.applyPortText(text)
			guard let self, !Task.isCancelled, token == self.pendingToken
			else { return }
			self.pendingTask = nil
			self.finishSubmission(
				revision: submittedRevision,
				startedEnabled: startedEnabled
			)
		}
		pendingTask = task
		return task
	}

	private func finishSubmission(
		revision submittedRevision: Int,
		startedEnabled: Bool
	) {
		let effectivePort = model.port
		syncedPort = effectivePort
		guard revision == submittedRevision else { return }
		guard !startedEnabled || model.isEnabled else { return }
		let effectiveText = String(effectivePort)
		if draft != effectiveText {
			draft = effectiveText
			revision += 1
		}
		handledRevision = revision
	}
}
