import Foundation
import Testing

@testable import Put

extension MCPJSONRPCHandlerTests {
	@Test func toolsListReturnsExpectedSchemas() async throws {
		let (handler, _) = try makeHandler()
		let response = try await send(
			handler,
			MCPTestSupport.requestBody(id: .integer(1), method: "tools/list")
		)
		let root = try MCPTestSupport.responseObject(response)
		let result = try #require(root["result"]?.objectValue)
		let tools = try #require(result["tools"]?.arrayValue)
		#expect(tools.count == 6)
		#expect(
			tools.compactMap { $0.objectValue?["name"]?.stringValue } == [
				"list_register_bins", "search_registers", "get_register",
				"list_recent_registers", "create_register_bin", "move_register",
			]
		)

		let list = try #require(tools[0].objectValue)
		#expect(list["description"]?.stringValue?.isEmpty == false)
		let listInput = try #require(list["inputSchema"]?.objectValue)
		#expect(listInput["type"]?.stringValue == "object")
		#expect(listInput["properties"]?.objectValue?.isEmpty == true)
		#expect(listInput["additionalProperties"]?.boolValue == false)
		#expect(list["outputSchema"]?.objectValue != nil)

		let search = try #require(tools[1].objectValue)
		let searchInput = try #require(search["inputSchema"]?.objectValue)
		#expect(searchInput["type"]?.stringValue == "object")
		#expect(searchInput["additionalProperties"]?.boolValue == false)
		let properties = try #require(searchInput["properties"]?.objectValue)
		#expect(
			properties["query"]?.objectValue?["type"]?.stringValue == "string"
		)
		#expect(
			properties["register_bin_id"]?.objectValue?["format"]?.stringValue
				== "uuid"
		)
		let kind = try #require(properties["kind"]?.objectValue)
		#expect(
			kind["enum"]?.arrayValue?.compactMap(\.stringValue) == [
				"text", "richText", "link", "image", "files",
			]
		)
		let limit = try #require(properties["limit"]?.objectValue)
		#expect(limit["type"]?.stringValue == "integer")
		#expect(limit["minimum"]?.intValue == 1)
		#expect(limit["maximum"]?.intValue == 100)
		#expect(limit["default"]?.intValue == 20)
		#expect(search["outputSchema"]?.objectValue != nil)

		let get = try #require(tools[2].objectValue)
		#expect(get["description"]?.stringValue?.isEmpty == false)
		let getInput = try #require(get["inputSchema"]?.objectValue)
		#expect(getInput["type"]?.stringValue == "object")
		#expect(getInput["additionalProperties"]?.boolValue == false)
		#expect(
			getInput["required"]?.arrayValue?.compactMap(\.stringValue) == [
				"id"
			]
		)
		let getProperties = try #require(getInput["properties"]?.objectValue)
		#expect(
			getProperties["id"]?.objectValue?["type"]?.stringValue == "string"
		)
		#expect(
			getProperties["id"]?.objectValue?["format"]?.stringValue == "uuid"
		)
		let getOutput = try #require(get["outputSchema"]?.objectValue)
		let getOutputProperties = try #require(
			getOutput["properties"]?.objectValue
		)
		for key in [
			"id", "kind", "text", "urls", "file_names", "source_app",
			"registerBin",
			"capture_time", "entry_time", "is_local_only", "has_image_data",
			"has_file_data",
		] {
			#expect(getOutputProperties[key] != nil)
			#expect(
				getOutput["required"]?.arrayValue?.contains(.string(key))
					== true
			)
		}
		#expect(
			getOutputProperties["urls"]?.objectValue?["type"]?.stringValue
				== "array"
		)
		#expect(
			getOutputProperties["file_names"]?.objectValue?["type"]?.stringValue
				== "array"
		)
		#expect(
			getOutputProperties["is_local_only"]?.objectValue?["type"]?
				.stringValue
				== "boolean"
		)

		let recent = try #require(tools[3].objectValue)
		#expect(recent["description"]?.stringValue?.isEmpty == false)
		let recentInput = try #require(recent["inputSchema"]?.objectValue)
		#expect(recentInput["type"]?.stringValue == "object")
		#expect(recentInput["additionalProperties"]?.boolValue == false)
		let recentProperties = try #require(
			recentInput["properties"]?.objectValue
		)
		#expect(
			recentProperties["register_bin_id"]?.objectValue?["format"]?
				.stringValue == "uuid"
		)
		#expect(
			recentProperties["kind"]?.objectValue?["enum"]?.arrayValue?
				.compactMap(\.stringValue) == [
					"text", "richText", "link", "image", "files",
				]
		)
		let recentLimit = try #require(recentProperties["limit"]?.objectValue)
		#expect(recentLimit["type"]?.stringValue == "integer")
		#expect(recentLimit["minimum"]?.intValue == 1)
		#expect(recentLimit["maximum"]?.intValue == 100)
		#expect(recentLimit["default"]?.intValue == 20)
		#expect(recent["outputSchema"]?.objectValue != nil)

		let create = try #require(tools[4].objectValue)
		#expect(create["description"]?.stringValue?.isEmpty == false)
		let createInput = try #require(create["inputSchema"]?.objectValue)
		#expect(createInput["type"]?.stringValue == "object")
		#expect(createInput["additionalProperties"]?.boolValue == false)
		#expect(
			createInput["required"]?.arrayValue?.compactMap(\.stringValue) == [
				"name"
			]
		)
		let createProperties = try #require(
			createInput["properties"]?.objectValue
		)
		#expect(
			createProperties["name"]?.objectValue?["type"]?.stringValue
				== "string"
		)
		let color = try #require(createProperties["color"]?.objectValue)
		#expect(
			color["enum"]?.arrayValue?.compactMap(\.stringValue)
				== RegisterBinPalette.allCases.map(\.rawValue)
		)
		#expect(color["default"]?.stringValue == "gray")
		let createOutput = try #require(create["outputSchema"]?.objectValue)
		let createOutputProperties = try #require(
			createOutput["properties"]?.objectValue
		)
		#expect(createOutputProperties["name"]?.objectValue != nil)
		#expect(createOutputProperties["register_count"]?.objectValue != nil)

		let move = try #require(tools[5].objectValue)
		#expect(move["description"]?.stringValue?.isEmpty == false)
		let moveInput = try #require(move["inputSchema"]?.objectValue)
		#expect(moveInput["type"]?.stringValue == "object")
		#expect(moveInput["additionalProperties"]?.boolValue == false)
		#expect(
			moveInput["required"]?.arrayValue?.compactMap(\.stringValue) == [
				"register_id", "register_bin_id",
			]
		)
		let moveProperties = try #require(moveInput["properties"]?.objectValue)
		#expect(
			moveProperties["register_id"]?.objectValue?["format"]?.stringValue
				== "uuid"
		)
		#expect(
			moveProperties["register_bin_id"]?.objectValue?["format"]?
				.stringValue == "uuid"
		)
		let moveOutput = try #require(move["outputSchema"]?.objectValue)
		let moveOutputProperties = try #require(
			moveOutput["properties"]?.objectValue
		)
		#expect(moveOutputProperties["text_preview"]?.objectValue != nil)
		#expect(moveOutputProperties["registerBin"]?.objectValue != nil)
	}
}
