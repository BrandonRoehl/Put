import Foundation

@testable import Put

extension RegisterSelection {
	func selectedRegisterIDs(orderedBy orderedIDs: [UUID]) -> [UUID] {
		orderedSelectedIDs(in: orderedIDs)
	}
}
