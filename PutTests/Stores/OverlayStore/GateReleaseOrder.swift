import Foundation
import Testing

/// Order in which a test releases held loader generations.
enum GateReleaseOrder: String, CaseIterable, Sendable,
	CustomTestStringConvertible
{
	case ascending
	case descending

	var testDescription: String { rawValue }

	func ordered<T: Comparable>(_ values: [T]) -> [T] {
		switch self {
		case .ascending:
			return values.sorted()
		case .descending:
			return values.sorted(by: >)
		}
	}
}
