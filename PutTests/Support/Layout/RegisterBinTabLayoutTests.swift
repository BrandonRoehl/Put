import CoreGraphics
import Foundation
import Testing

@testable import Put

struct RegisterBinTabLayoutTests {
	func board(
		_ name: String,
		id: UUID = UUID()
	) -> RegisterBinSnapshot {
		RegisterBinSnapshot(id: id, name: name)
	}

	func fixedMeasure(_ width: CGFloat) -> (String, CGFloat) -> CGFloat {
		{ _, _ in width }
	}
}
