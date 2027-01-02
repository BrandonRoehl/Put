import Foundation
import Testing

@testable import Put

enum MCPTestSupport {
	static let base = CaptureTestSupport.baseTime

	static func makeStore() throws -> SwiftDataPutStore {
		let store = try StorageFixtures.makeStore()
		try store.saveRegisterBin(.clipboardHistory(updatedAt: base))
		return store
	}

	static func data(_ value: MCPJSONValue) throws -> Data {
		try MCPJSONCoding.encode(value)
	}

	static func objectData(_ object: [String: MCPJSONValue]) throws -> Data {
		try MCPJSONCoding.encode(MCPJSONValue.object(object))
	}

	static func requestBody(
		id: MCPJSONValue? = .integer(1),
		method: String,
		params: MCPJSONValue? = nil
	) -> MCPJSONValue {
		var object: [String: MCPJSONValue] = [
			"jsonrpc": .string("2.0"),
			"method": .string(method),
		]
		if let id { object["id"] = id }
		if let params { object["params"] = params }
		return .object(object)
	}

	static func decode(_ response: MCPHTTPResponse) throws -> MCPJSONValue {
		try MCPJSONCoding.decode(MCPJSONValue.self, from: response.body)
	}

	static func responseObject(_ response: MCPHTTPResponse) throws -> [String:
		MCPJSONValue]
	{
		try #require(try decode(response).objectValue)
	}

	static func saveRegister(
		id: UUID = UUID(),
		boardID: UUID,
		kind: RegisterKind = .text,
		text: String? = nil,
		sourceBundleID: String? = nil,
		sourceAppName: String? = nil,
		snapshotPayload: Data? = nil,
		localPayload: Data? = nil,
		localMetadataPayload: Data? = nil,
		captureTime: Date? = nil,
		entryTime: Date? = nil,
		in store: any PutStore
	) throws -> RegisterSnapshot {
		let capture = captureTime ?? base
		let entry = entryTime ?? capture
		let register = RegisterSnapshot(
			id: id,
			registerBinID: boardID,
			kind: kind,
			text: text,
			sourceAppBundleID: sourceBundleID,
			sourceAppName: sourceAppName,
			snapshotPayload: snapshotPayload,
			localPayload: localPayload,
			localMetadataPayload: localMetadataPayload,
			isSyncEligible: kind.supportsSync && localPayload == nil,
			captureTime: capture,
			entryTime: entry,
			updatedAt: entry
		)
		try store.saveRegister(register)
		return register
	}

	static func saveBoard(
		id: UUID = UUID(),
		name: String,
		color: RegisterBinPalette = .gray,
		order: Int,
		in store: any PutStore
	) throws -> RegisterBinSnapshot {
		let board = RegisterBinSnapshot(
			id: id,
			name: name,
			colorName: color.rawValue,
			orderIndex: order,
			updatedAt: base
		)
		try store.saveRegisterBin(board)
		return board
	}
}
