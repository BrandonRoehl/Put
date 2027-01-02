import Foundation
import Testing

@testable import Put

@MainActor
struct SettingsPreviewTests {
	@Test
	func sceneContentMCPCopyUsesIsolatedPasteboardAndTracksOwnWrites() throws {
		let content = SettingsPreview.sceneContent()
		let pasteboard = try #require(
			content.mcpModel.pasteboard as? PreviewPasteboardAdapter
		)

		#expect(content.mcpModel.copyEndpoint())
		#expect(pasteboard.writtenSnapshots.count == 1)
		#expect(
			pasteboard.writtenSnapshots.last?.plainTextProjection
				== content.mcpModel.endpoint
		)
		#expect(pasteboard.recordedOwnWrites == [pasteboard.changeCount])
	}
}
