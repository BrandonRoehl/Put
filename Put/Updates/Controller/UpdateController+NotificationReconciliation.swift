#if PUT_SPARKLE_SUPPORTED
	import Foundation

	extension UpdateController {
		func reconcileNotifications(invalidateAll: Bool = false) {
			guard notificationService != nil, !isTornDown else { return }
			notificationGeneration += 1
			let generation = notificationGeneration
			retryNotificationOnActivation = false
			enqueueNotificationWork { [weak self] in
				await self?.performReconcile(
					generation: generation,
					reason: invalidateAll ? .invalidateAll : .stateChange
				)
			}
		}

		private func notificationCandidate() -> NotificationCandidate? {
			guard let offer, !offer.userInitiated else { return nil }
			guard updateRemindersEnabled, automaticallyChecksForUpdates else {
				return nil
			}
			let identifier = UpdateNotificationPresentation.identifier(
				forBuild: offer.buildVersion
			)
			let request: UpdateNotificationRequest?
			if effectiveAutomaticallyDownloadsUpdates && !offer.isReadyToRestart
			{
				request = nil
			} else {
				request = UpdateNotificationPresentation.request(for: offer)
			}
			return NotificationCandidate(
				buildVersion: offer.buildVersion,
				identifier: identifier,
				request: request
			)
		}

		private func wantsNotification(forBuild build: String) -> Bool {
			notificationCandidate()?.buildVersion == build
		}

		func performReconcile(
			generation: Int,
			reason: ReconciliationReason
		) async {
			guard generation == notificationGeneration,
				let service = notificationService
			else { return }
			let candidate = notificationCandidate()
			let hasOffer = offer != nil
			let authorization = await service.authorizationStatus()
			guard generation == notificationGeneration, !isTornDown else {
				return
			}
			if reason == .activation,
				authorization == notificationAuthorization,
				!retryNotificationOnActivation
			{
				return
			}
			retryNotificationOnActivation = false
			notificationAuthorization = authorization

			let effectiveCandidate =
				authorization == .authorized ? candidate : nil
			let desiredID = effectiveCandidate?.identifier
			let pending = await service.pendingIdentifiers()
			guard generation == notificationGeneration, !isTornDown else {
				return
			}
			let delivered = await service.deliveredIdentifiers()
			guard generation == notificationGeneration, !isTornDown else {
				return
			}

			let existingPutIDs = Set(
				(pending + delivered).filter {
					$0.hasPrefix(
						UpdateNotificationPresentation.identifierPrefix
					)
				}
			)
			let idsToRemove: Set<String>
			if reason == .invalidateAll || authorization != .authorized {
				idsToRemove = existingPutIDs
			} else if let desiredID {
				idsToRemove = existingPutIDs.subtracting([desiredID])
			} else if hasOffer {
				idsToRemove = existingPutIDs
			} else {
				let installedBuild = Int(installedVersion.buildVersion)
				idsToRemove = Set(
					existingPutIDs.filter { identifier in
						guard
							let build = UpdateNotificationPresentation.build(
								fromIdentifier: identifier
							),
							let buildNumber = Int(build),
							let installedBuild
						else {
							return false
						}
						return buildNumber <= installedBuild
					}
				)
			}

			if !idsToRemove.isEmpty {
				let list = Array(idsToRemove)
				await service.removePending(identifiers: list)
				guard generation == notificationGeneration, !isTornDown else {
					return
				}
				await service.removeDelivered(identifiers: list)
				guard generation == notificationGeneration, !isTornDown else {
					return
				}
			}

			guard let desired = effectiveCandidate,
				let request = desired.request
			else { return }
			guard
				!notificationLedger.notifiedBuilds().contains(
					desired.buildVersion
				)
			else {
				return
			}

			requestOwners[desired.identifier] = generation
			do {
				try await service.add(request)
			} catch {
				if generation == notificationGeneration {
					retryNotificationOnActivation = true
				}
				requestOwners[desired.identifier] = nil
				return
			}
			notificationLedger.markNotified(build: desired.buildVersion)

			// Revalidate after every await, including a successful submission.
			let latestAuthorization = await service.authorizationStatus()
			if generation == notificationGeneration, !isTornDown {
				notificationAuthorization = latestAuthorization
			}
			let stillWanted =
				generation == notificationGeneration
				&& !isTornDown
				&& latestAuthorization == .authorized
				&& wantsNotification(forBuild: desired.buildVersion)
			if !stillWanted, requestOwners[desired.identifier] == generation {
				await service.removePending(identifiers: [desired.identifier])
				await service.removeDelivered(identifiers: [desired.identifier])
				requestOwners[desired.identifier] = nil
			}
		}
	}
#endif
