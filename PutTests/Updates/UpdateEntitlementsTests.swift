import Foundation
import Testing

@testable import Put

struct UpdateEntitlementsTests {
	static var repositoryRoot: URL {
		URL(fileURLWithPath: #filePath)
			.deletingLastPathComponent()
			.deletingLastPathComponent()
			.deletingLastPathComponent()
	}

	static func targetBlock(named name: String, in project: String)
		throws -> String
	{
		let marker = "\"name\": \"\(name)\",\n      \"id\": \""
		let start = try #require(project.range(of: marker)?.lowerBound)
		let remainder = project[start...]
		if let end = remainder.range(of: "\n    }, {")?.lowerBound {
			return String(remainder[..<end])
		}
		return String(remainder)
	}

	@Test func packageResolutionPinsSparkle2112() throws {
		let resolved = try String(
			contentsOf: Self.repositoryRoot.appendingPathComponent(
				"Put.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved"
			),
			encoding: .utf8
		)
		#expect(resolved.contains("\"identity\" : \"sparkle\""))
		#expect(resolved.contains("\"version\" : \"2.11.2\""))
		#expect(
			resolved.contains(
				"\"revision\" : \"436ee087635f9632a2337e3f8ad0d91a6daeff65\""
			)
		)
	}
}
