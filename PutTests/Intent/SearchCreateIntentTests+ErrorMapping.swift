import Foundation
import Testing

@testable import Put

extension SearchCreateIntentTests {
	enum FailureScenario: String, CaseIterable, Sendable {
		case blankTextEmpty
		case blankTextWhitespace
		case blankLink
		case relativeLink
		case fileLink
		case malformedLink
		case missingDestinationText
		case missingDestinationLink
		case missingDestinationSearch
		case lockedDestinationText
		case lockedDestinationLink
		case lockedDestinationSearch
		case storageFailureText
		case storageFailureLink
	}

	@Test(arguments: FailureScenario.allCases)
	func createAndSearchFailuresThrowTypedLocalizedErrors(
		_ scenario: FailureScenario
	) async throws {
		let store = try IntentFixtures.makeStore()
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
		let missingID = UUID()
		let lockedEntity = RegisterBinEntity(
			snapshot: try #require(try store.registerBin(id: locked.id))
		)
		let missingEntity = RegisterBinEntity(
			snapshot: RegisterBinSnapshot(
				id: missingID,
				name: "Missing",
				colorName: RegisterBinPalette.gray.rawValue,
				orderIndex: 2
			)
		)

		switch scenario {
		case .blankTextEmpty:
			await expectPutIntentError(.blankText) {
				try CreateTextRegisterIntent.resolve(
					text: "",
					registerBin: nil,
					services: services
				)
			}
		case .blankTextWhitespace:
			await expectPutIntentError(.blankText) {
				try CreateTextRegisterIntent.resolve(
					text: " \n\t ",
					registerBin: nil,
					services: services
				)
			}
		case .blankLink:
			let url = try #require(URL(string: "   "))
			await expectPutIntentError(.blankURL) {
				try CreateLinkRegisterIntent.resolve(
					url: url,
					registerBin: nil,
					services: services
				)
			}
		case .relativeLink:
			let url = try #require(URL(string: "relative/path"))
			await expectPutIntentError(.relativeURL) {
				try CreateLinkRegisterIntent.resolve(
					url: url,
					registerBin: nil,
					services: services
				)
			}
		case .fileLink:
			let url = URL(fileURLWithPath: "/tmp/note.txt")
			await expectPutIntentError(.fileURLNotAllowed) {
				try CreateLinkRegisterIntent.resolve(
					url: url,
					registerBin: nil,
					services: services
				)
			}
		case .malformedLink:
			let url = try #require(URL(string: "https://"))
			await expectPutIntentError(.invalidURL) {
				try CreateLinkRegisterIntent.resolve(
					url: url,
					registerBin: nil,
					services: services
				)
			}
		case .missingDestinationText:
			await expectPutIntentError(.registerBinNotFound(missingID)) {
				try CreateTextRegisterIntent.resolve(
					text: "hello",
					registerBin: missingEntity,
					services: services
				)
			}
		case .missingDestinationLink:
			let url = try #require(URL(string: "https://example.com"))
			await expectPutIntentError(.registerBinNotFound(missingID)) {
				try CreateLinkRegisterIntent.resolve(
					url: url,
					registerBin: missingEntity,
					services: services
				)
			}
		case .missingDestinationSearch:
			await expectPutIntentError(.registerBinNotFound(missingID)) {
				try await SearchRegistersIntent.resolve(
					query: "needle",
					registerBin: missingEntity,
					kind: .any,
					services: services
				)
			}
		case .lockedDestinationText:
			await expectPutIntentError(.registerBinInaccessible(locked.id)) {
				try CreateTextRegisterIntent.resolve(
					text: "hello",
					registerBin: lockedEntity,
					services: services
				)
			}
		case .lockedDestinationLink:
			let url = try #require(URL(string: "https://example.com"))
			await expectPutIntentError(.registerBinInaccessible(locked.id)) {
				try CreateLinkRegisterIntent.resolve(
					url: url,
					registerBin: lockedEntity,
					services: services
				)
			}
		case .lockedDestinationSearch:
			await expectPutIntentError(.registerBinInaccessible(locked.id)) {
				try await SearchRegistersIntent.resolve(
					query: "needle",
					registerBin: lockedEntity,
					kind: .any,
					services: services
				)
			}
		case .storageFailureText:
			store.injectedSaveFailure = IntentSaveFailure()
			await expectPutIntentError(.storageFailure) {
				try CreateTextRegisterIntent.resolve(
					text: "save fails",
					registerBin: nil,
					services: services
				)
			}
		case .storageFailureLink:
			store.injectedSaveFailure = IntentSaveFailure()
			let url = try #require(URL(string: "https://example.com"))
			await expectPutIntentError(.storageFailure) {
				try CreateLinkRegisterIntent.resolve(
					url: url,
					registerBin: nil,
					services: services
				)
			}
		}

		#expect(try store.registers().isEmpty)
	}
}
