import Foundation
import Testing

@testable import Put

nonisolated final class LocalLoaderMissingReferenceStub:
	MissingReferenceChecking,
	@unchecked Sendable
{
	private let missingByID: [UUID: [MissingFileReference]]

	init(_ missingByID: [UUID: [MissingFileReference]]) {
		self.missingByID = missingByID
	}

	func missingReferences(for register: RegisterSnapshot)
		-> [MissingFileReference]
	{
		missingByID[register.id] ?? []
	}
}
