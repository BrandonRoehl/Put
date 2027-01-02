import Foundation
import Testing

@testable import Put

nonisolated enum RelinkManagedOperation: Equatable, Sendable {
	case makeStaging
	case copy(source: URL, destination: URL)
	case byteCount(URL)
	case commit
	case delete(URL)
}
