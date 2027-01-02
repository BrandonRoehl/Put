import Foundation

@testable import Put

final class FakeFrontmostAppProvider: FrontmostAppProviding {
	var app: SourceApp?
	private(set) var requests = 0

	func frontmostApp() -> SourceApp? {
		requests += 1
		return app
	}
}
