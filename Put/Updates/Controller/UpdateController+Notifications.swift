#if PUT_SPARKLE_SUPPORTED
	import Foundation

	extension UpdateController {
		/// Refreshes authorization on app activation without prompting.
		func handleAppActivation() {
			guard notificationService != nil, !isTornDown,
				!activationRefreshQueued
			else { return }
			activationRefreshQueued = true
			let generation = notificationGeneration
			enqueueNotificationWork { [weak self] in
				guard let self else { return }
				self.activationRefreshQueued = false
				await self.performReconcile(
					generation: generation,
					reason: .activation
				)
			}
		}

		/// First interactive launch or interactive reopen: request authorization only while undetermined.
		func handleInteractiveUse() {
			guard isAvailable, automaticallyChecksForUpdates,
				updateRemindersEnabled
			else { return }
			requestNotificationAuthorizationIfNeeded()
		}

		func openNotificationSettings() {
			notificationService?.openNotificationSettings()
		}

		/// Routes a notification click through the live controller without toggling the overlay.
		func handleNotificationClick(identifier: String) {
			guard
				let build = UpdateNotificationPresentation.build(
					fromIdentifier: identifier
				)
			else {
				return
			}
			guard didStart else {
				pendingNotificationClickBuild = build
				return
			}
			processNotificationClick(build: build)
		}

		/// Test seam awaiting all serialized notification work queued so far.
		func waitForNotificationWork() async {
			while true {
				let version = notificationWorkVersion
				let tail = notificationWorkTail
				await tail?.value
				if version == notificationWorkVersion {
					return
				}
			}
		}

		func requestNotificationAuthorizationIfNeeded() {
			guard let service = notificationService, !isTornDown else { return }
			guard isAvailable, automaticallyChecksForUpdates,
				updateRemindersEnabled
			else {
				reconcileNotifications(invalidateAll: !updateRemindersEnabled)
				return
			}
			guard !didRequestNotificationAuthorization else { return }
			didRequestNotificationAuthorization = true
			let teardown = teardownGeneration
			enqueueNotificationWork { [weak self] in
				let current = await service.authorizationStatus()
				guard let self, teardown == self.teardownGeneration,
					!self.isTornDown
				else {
					return
				}
				if current == .notDetermined {
					guard self.updateRemindersEnabled,
						self.adapter?.automaticallyChecksForUpdates == true
					else {
						self.didRequestNotificationAuthorization = false
						return
					}
					let result = await service.requestAuthorization()
					guard teardown == self.teardownGeneration, !self.isTornDown
					else {
						return
					}
					self.notificationAuthorization = result
				} else {
					self.notificationAuthorization = current
				}
				self.reconcileNotifications(
					invalidateAll: self.notificationAuthorization != .authorized
				)
			}
		}

		func processNotificationClick(build: String) {
			removeNotifications(forBuild: build)
			checkForUpdates()
		}

		func removeNotifications(forBuild build: String) {
			guard notificationService != nil, !isTornDown else { return }
			let identifier = UpdateNotificationPresentation.identifier(
				forBuild: build
			)
			enqueueNotificationWork { [weak self] in
				guard let self, !self.isTornDown,
					let service = self.notificationService
				else {
					return
				}
				await service.removePending(identifiers: [identifier])
				await service.removeDelivered(identifiers: [identifier])
			}
		}

		func enqueueNotificationWork(
			_ work: @escaping @MainActor () async -> Void
		) {
			notificationWorkVersion += 1
			let previous = notificationWorkTail
			let task = Task { @MainActor in
				await previous?.value
				await work()
			}
			notificationWorkTail = task
		}
	}
#endif
