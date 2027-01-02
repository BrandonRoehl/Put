import Foundation
import Testing

@testable import Put

extension SearchCreateIntentTests {
	@Test func searchAndCreateIntentResolversUseSharedServicesAndRefreshHooks()
		async throws
	{
		let store = try StorageFixtures.makeStore()
		let timestamp = base.addingTimeInterval(7)
		let services = PutAppServices(store: store, now: { timestamp })
		var reloadCount = 0
		var syncCount = 0
		services.configureRefreshHooks(
			reloadOverlay: { reloadCount += 1 },
			refreshSync: { syncCount += 1 },
			presentOverlay: {}
		)

		let empty = try await SearchRegistersIntent.resolve(
			query: "anything",
			registerBin: nil,
			kind: .any,
			services: services
		)
		#expect(empty.isEmpty)
		#expect(services.isPrepared)
		#expect(reloadCount == 0)
		#expect(syncCount == 0)

		let work = try store.createRegisterBin(
			name: "Work",
			color: .purple,
			at: base
		)
		let workEntity = RegisterBinEntity(snapshot: work)
		let textEntity = try CreateTextRegisterIntent.resolve(
			text: "Roadmap résumé",
			registerBin: nil,
			services: services
		)
		#expect(textEntity.kind == .text)
		#expect(textEntity.registerBinName == "Clipboard History")
		#expect(textEntity.summary == "Roadmap résumé")
		#expect(textEntity.captureTime == timestamp)
		#expect(textEntity.entryTime == timestamp)
		#expect(reloadCount == 1)
		#expect(syncCount == 1)

		let url = try #require(URL(string: "https://example.com/roadmap"))
		let linkEntity = try CreateLinkRegisterIntent.resolve(
			url: url,
			registerBin: workEntity,
			services: services
		)
		#expect(linkEntity.kind == .link)
		#expect(linkEntity.registerBinName == "Work")
		#expect(linkEntity.summary == url.absoluteString)
		#expect(linkEntity.entryTime == timestamp)
		#expect(reloadCount == 2)
		#expect(syncCount == 2)

		let all = try await SearchRegistersIntent.resolve(
			query: "roadmap",
			registerBin: nil,
			kind: .any,
			services: services
		)
		#expect(all.map(\.id) == [textEntity.id, linkEntity.id])
		let linksOnly = try await SearchRegistersIntent.resolve(
			query: "roadmap",
			registerBin: nil,
			kind: .link,
			services: services
		)
		#expect(linksOnly.map(\.id) == [linkEntity.id])
		let workOnly = try await SearchRegistersIntent.resolve(
			query: "roadmap",
			registerBin: workEntity,
			kind: .any,
			services: services
		)
		#expect(workOnly.map(\.id) == [linkEntity.id])
		let limited = try await SearchRegistersIntent.resolve(
			query: "roadmap",
			registerBin: nil,
			kind: .any,
			limit: 1,
			services: services
		)
		#expect(limited.map(\.id) == [textEntity.id])
	}

	@Test func searchAndCreateIntentsRejectLockedRegisterBinTargets()
		async throws
	{
		let store = try StorageFixtures.makeStore()
		let access = FakeRegisterBinAccess()
		let services = PutAppServices(
			store: store,
			access: access,
			now: { self.base }
		)
		try services.prepare()
		let locked = try store.createRegisterBin(
			name: "Locked",
			color: .red,
			at: base
		)
		access.lockedBoardIDs.insert(locked.id)
		let lockedEntity = RegisterBinEntity(snapshot: locked)
		try IntentFixtures.saveRegister(
			in: store,
			on: locked.id,
			text: "secret needle",
			entryTime: base
		)
		var reloadCount = 0
		var syncCount = 0
		services.configureRefreshHooks(
			reloadOverlay: { reloadCount += 1 },
			refreshSync: { syncCount += 1 },
			presentOverlay: {}
		)

		let lockedID = locked.id
		#expect(throws: PutIntentError.registerBinInaccessible(lockedID)) {
			try CreateTextRegisterIntent.resolve(
				text: "new text",
				registerBin: lockedEntity,
				services: services
			)
		}
		let url = try #require(URL(string: "https://example.com"))
		#expect(throws: PutIntentError.registerBinInaccessible(lockedID)) {
			try CreateLinkRegisterIntent.resolve(
				url: url,
				registerBin: lockedEntity,
				services: services
			)
		}
		await #expect(throws: PutIntentError.registerBinInaccessible(lockedID))
		{
			try await SearchRegistersIntent.resolve(
				query: "needle",
				registerBin: lockedEntity,
				kind: .any,
				services: services
			)
		}
		let unfiltered = try await SearchRegistersIntent.resolve(
			query: "needle",
			registerBin: nil,
			kind: .any,
			services: services
		)
		#expect(unfiltered.isEmpty)
		#expect(reloadCount == 0)
		#expect(syncCount == 0)
	}
}
