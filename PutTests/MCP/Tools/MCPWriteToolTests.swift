import Foundation
import Testing

@testable import Put

struct MCPWriteToolTests {
	let base = MCPTestSupport.base
	let historyID = RegisterBinIdentifiers.clipboardHistory

	func date(from value: MCPJSONValue?) -> Date? {
		guard let string = value?.stringValue else { return nil }
		let formatter = ISO8601DateFormatter()
		formatter.formatOptions = [
			.withInternetDateTime, .withFractionalSeconds,
		]
		return formatter.date(from: string)
	}

	@Test func createRegisterBinTrimsNameDefaultsGrayAndNotifiesOnce()
		async throws
	{
		let store = try MCPTestSupport.makeStore()
		let creationDate = base.addingTimeInterval(500)
		var refreshCount = 0
		let service = PutMCPToolService(
			store: store,
			access: UnrestrictedRegisterBinAccess(),
			now: { creationDate },
			onStoreMutated: { refreshCount += 1 }
		)

		let result = try await service.callTool(
			name: "create_register_bin",
			arguments: ["name": .string("  Work \n")]
		)
		let summary = try #require(result.objectValue)
		let idString = try #require(summary["id"]?.stringValue)
		let id = try #require(UUID(uuidString: idString))
		#expect(summary["name"]?.stringValue == "Work")
		#expect(summary["color"]?.stringValue == "gray")
		#expect(summary["is_clipboard_history"]?.boolValue == false)
		#expect(summary["register_count"]?.intValue == 0)
		#expect(refreshCount == 1)

		let board = try #require(try store.registerBin(id: id))
		#expect(board.name == "Work")
		#expect(board.colorName == RegisterBinPalette.gray.rawValue)
		#expect(board.orderIndex == 1)
		#expect(board.updatedAt == creationDate)
		#expect(try store.registerBins().map(\.id) == [historyID, id])

		let colored = try await service.callTool(
			name: "create_register_bin",
			arguments: [
				"name": .string("  Work  "),
				"color": .string("purple"),
			]
		)
		let coloredSummary = try #require(colored.objectValue)
		let coloredIDString = try #require(coloredSummary["id"]?.stringValue)
		let coloredID = try #require(UUID(uuidString: coloredIDString))
		#expect(coloredID != id)
		#expect(coloredSummary["name"]?.stringValue == "Work")
		#expect(coloredSummary["color"]?.stringValue == "purple")
		#expect(refreshCount == 2)
		let coloredBoard = try #require(try store.registerBin(id: coloredID))
		#expect(coloredBoard.colorName == RegisterBinPalette.purple.rawValue)
		#expect(coloredBoard.orderIndex == 2)
		#expect(
			try store.registerBins().map(\.id) == [historyID, id, coloredID]
		)
	}

	@Test func createRegisterBinAcceptsEveryPaletteColor() async throws {
		let store = try MCPTestSupport.makeStore()
		let service = PutMCPToolService(
			store: store,
			access: UnrestrictedRegisterBinAccess()
		)
		for color in RegisterBinPalette.allCases {
			let result = try await service.callTool(
				name: "create_register_bin",
				arguments: [
					"name": .string(color.displayName),
					"color": .string(color.rawValue),
				]
			)
			#expect(result.objectValue?["color"]?.stringValue == color.rawValue)
		}
		#expect(
			try store.registerBins().filter(\.isCustom).count
				== RegisterBinPalette.allCases.count
		)
	}

	@Test func createRegisterBinStorageFailureReturnsToolErrorWithoutRefresh()
		async throws
	{
		let store = try MCPTestSupport.makeStore()
		let before = try store.registerBins()
		var refreshCount = 0
		let service = PutMCPToolService(
			store: store,
			access: UnrestrictedRegisterBinAccess(),
			onStoreMutated: { refreshCount += 1 }
		)
		store.injectedSaveFailure = MCPWriteTestError.saveFailed

		await #expect(throws: MCPToolServiceError.toolError("Storage failure"))
		{
			try await service.callTool(
				name: "create_register_bin",
				arguments: ["name": .string("Unsaved")]
			)
		}

		#expect(try store.registerBins() == before)
		#expect(refreshCount == 0)
	}
}
