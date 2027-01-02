import Foundation

@testable import Put

nonisolated enum RecordedManagedOperation: Equatable, Sendable {
	case makeStaging
	case copy(source: URL, destination: URL)
	case byteCount(URL)
	case commit
	case delete(URL)
}
