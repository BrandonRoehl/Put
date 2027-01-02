import Foundation
import Testing

@testable import Put

enum RelinkTestError: Error, Equatable {
	case failed
	case saveFailed
}
