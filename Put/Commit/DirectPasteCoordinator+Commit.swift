import Foundation

extension DirectPasteCoordinator {
	/// Plans and executes a commit. Returns a task covering preparation and any activation wait.
	@discardableResult
	func commit(
		_ register: RegisterSnapshot,
		plainTextOnly: Bool,
		fileReferences: (any CommitFileResolving)?,
		previousApp: PreviousAppTarget?,
		beforeCompletion: @escaping () -> Void,
		backgroundCapturePaused: Bool = false,
		allowDirectPaste: Bool = true
	) -> Task<Void, Never> {
		actionGeneration &+= 1
		let generation = actionGeneration
		actionTask?.cancel()
		actionTask = nil
		let pasteImagesAsFiles: Bool
		if let store {
			pasteImagesAsFiles =
				(try? store.pasteImagesAsFiles())
				?? GeneralSettingDefaults.pasteImagesAsFiles
		} else {
			pasteImagesAsFiles = GeneralSettingDefaults.pasteImagesAsFiles
		}
		let request = CommitPlanner.request(
			for: register,
			plainTextOnly: plainTextOnly,
			fileReferences: fileReferences,
			backgroundCapturePaused: backgroundCapturePaused,
			pasteImagesAsFiles: pasteImagesAsFiles,
			imageExporter: imageExporter
		)
		let task = Task { [weak self] in
			guard let self else { return }
			defer {
				if self.isCurrent(generation) {
					self.actionTask = nil
				}
			}
			await self.performCommit(
				request,
				previousApp: previousApp,
				beforeCompletion: beforeCompletion,
				allowDirectPaste: allowDirectPaste,
				generation: generation
			)
		}
		if isCurrent(generation) {
			actionTask = task
		} else {
			task.cancel()
		}
		return task
	}

	private func performCommit(
		_ request: CommitPlanRequest,
		previousApp: PreviousAppTarget?,
		beforeCompletion: @escaping () -> Void,
		allowDirectPaste: Bool,
		generation: Int
	) async {
		guard !Task.isCancelled, isCurrent(generation) else { return }
		guard let preparedPlan = await commitPlanner.prepare(request) else {
			return
		}
		guard !Task.isCancelled, isCurrent(generation) else { return }

		let availability =
			allowDirectPaste
			? currentAvailability(allowingPrompt: true) : .unavailable
		guard !Task.isCancelled, isCurrent(generation) else { return }
		var plan = preparedPlan
		plan.action = CommitPlanner.action(for: availability)

		switch plan.action {
		case .copyOnly:
			executeCopyOnly(
				plan,
				previousApp: previousApp,
				beforeCompletion: beforeCompletion,
				generation: generation
			)
		case .directPaste:
			await executeDirectPaste(
				plan,
				previousApp: previousApp,
				beforeCompletion: beforeCompletion,
				generation: generation
			)
		}
	}

	private func executeCopyOnly(
		_ plan: CommitPlan,
		previousApp: PreviousAppTarget?,
		beforeCompletion: @escaping () -> Void,
		generation: Int
	) {
		guard !Task.isCancelled, isCurrent(generation) else { return }
		do {
			try commitExecutor.execute(plan) {
				beforeCompletion()
				previousApp?.activator.activate()
			}
		} catch {
			// Writing failed; leave the overlay open so the user can retry.
		}
	}

	private func executeDirectPaste(
		_ plan: CommitPlan,
		previousApp: PreviousAppTarget?,
		beforeCompletion: @escaping () -> Void,
		generation: Int
	) async {
		guard !Task.isCancelled, isCurrent(generation) else { return }
		var activationSucceeded = false
		do {
			try commitExecutor.write(plan) {
				beforeCompletion()
				activationSucceeded = previousApp?.activator.activate() ?? false
			}
		} catch {
			return
		}
		guard !Task.isCancelled, isCurrent(generation) else { return }
		guard activationSucceeded, let previousApp else {
			guard !Task.isCancelled, isCurrent(generation) else { return }
			commitExecutor.show(.copyOnly)
			return
		}
		let becameFrontmost = await activationWaiter.wait(
			for: previousApp.frontmost
		)
		guard !Task.isCancelled, isCurrent(generation) else { return }
		guard becameFrontmost else {
			commitExecutor.show(.copyOnly)
			return
		}
		guard !Task.isCancelled, isCurrent(generation) else { return }
		if !pasteKeystroke.postCommandV() {
			guard !Task.isCancelled, isCurrent(generation) else { return }
			commitExecutor.show(.copyOnly)
		}
	}

	private func isCurrent(_ generation: Int) -> Bool {
		generation == actionGeneration
	}
}
