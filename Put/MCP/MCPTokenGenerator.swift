import Foundation
import Security

nonisolated enum MCPTokenGenerator {
	static let byteCount = 32

	static func randomHex(byteCount: Int = MCPTokenGenerator.byteCount)
		-> String
	{
		let count = max(1, byteCount)
		var bytes = [UInt8](repeating: 0, count: count)
		let status = bytes.withUnsafeMutableBytes { buffer in
			SecRandomCopyBytes(
				kSecRandomDefault,
				buffer.count,
				buffer.baseAddress!
			)
		}
		if status != errSecSuccess {
			var generator = SystemRandomNumberGenerator()
			bytes = (0..<count).map { _ in
				UInt8.random(in: UInt8.min...UInt8.max, using: &generator)
			}
		}
		return bytes.map { String(format: "%02x", $0) }.joined()
	}
}
