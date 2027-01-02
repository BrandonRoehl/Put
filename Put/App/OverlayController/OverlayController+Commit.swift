import Foundation

extension OverlayController {
	@discardableResult
	func commit(
		_ register: RegisterSnapshot,
		canCommitValidated: Bool = false,
		allowDirectPaste: Bool = true
	) -> Task<Void, Never>? {
		if !canCommitValidated {
			guard store.canCommit(register) else { return nil }
		}
		let flags = modifierFlagsProvider()
		store.updateModifierFlags(flags)
		let plainTextOnly =
			store.alwaysPastePlainText || plainTextModifier.isHeld(in: flags)
		// Resolve at commit so a keyboard app switch changes the destination.
		let previousApp =
			store.isAuthenticatingRegisterBin ? nil : frontmostTarget()
		let task = directPaste.commit(
			register,
			plainTextOnly: plainTextOnly,
			fileReferences: store.fileReferences?.commitFileResolver,
			previousApp: previousApp,
			beforeCompletion: { [weak self] in
				self?.completeCommitDismissal()
				self?.store.recordCommit(registerID: register.id)
			},
			backgroundCapturePaused: accessController?.isBackgroundCapturePaused
				?? false,
			allowDirectPaste: allowDirectPaste
		)
		pendingCommitTask = task
		return task
	}

	/// Test seam: waits for the most recently started commit action.
	func waitForPendingCommit() async {
		await pendingCommitTask?.value
	}
}
