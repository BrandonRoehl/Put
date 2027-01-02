import Foundation
import Testing

@testable import Put

struct PutIntentErrorTests {
	nonisolated static let sampleID = UUID(
		uuidString: "11111111-2222-3333-4444-555555555555"
	)!

	nonisolated static let allErrors: [PutIntentError] = [
		.registerNotFound(sampleID),
		.registerBinNotFound(sampleID),
		.registerBinInaccessible(sampleID),
		.blankText,
		.blankURL,
		.relativeURL,
		.fileURLNotAllowed,
		.invalidURL,
		.storageFailure,
	]

	@Test(arguments: allErrors)
	func everyErrorExposesSharedLocalizedStringResource(
		_ error: PutIntentError
	) throws {
		let resource: LocalizedStringResource = error.localizedStringResource
		let resourceText = String(localized: resource)
		let description = try #require(error.errorDescription)

		#expect(!resourceText.isEmpty)
		#expect(description == resourceText)
		#expect(error.localizedDescription == description)
		#expect(!description.contains(Self.sampleID.uuidString))
		#expect(!description.contains(Self.sampleID.uuidString.lowercased()))
	}

	@Test func lockedRegisterBinErrorSuggestsRecoveryWithoutDisclosure()
		throws
	{
		let error = PutIntentError.registerBinInaccessible(Self.sampleID)
		let message = String(localized: error.localizedStringResource)

		#expect(message.localizedCaseInsensitiveContains("locked"))
		#expect(
			message.localizedCaseInsensitiveContains(
				"choose another accessible register bin"
			)
		)
		#expect(message.localizedCaseInsensitiveContains("session unlock"))
		#expect(message.localizedCaseInsensitiveContains("shortcuts"))
		#expect(message.localizedCaseInsensitiveContains("siri"))
		#expect(!message.contains(Self.sampleID.uuidString))
		#expect(!message.localizedCaseInsensitiveContains("secret"))
	}
}
