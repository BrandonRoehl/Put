import CoreTransferable
import Foundation
import Testing
import UniformTypeIdentifiers

@testable import Put

extension RegisterDragPayloadTests {
	struct LoadFailure: Error {}

	func loadInternalPayload(
		from provider: NSItemProvider
	) async throws -> PutDragPayload {
		try await withCheckedThrowingContinuation { continuation in
			_ = provider.loadTransferable(type: PutDragPayload.self) { result in
				continuation.resume(with: result)
			}
		}
	}

	func loadFileURLFile(
		from provider: NSItemProvider
	) async throws -> (name: String, data: Data) {
		try await withCheckedThrowingContinuation { continuation in
			provider.loadFileRepresentation(
				forTypeIdentifier: UTType.fileURL.identifier
			) { url, error in
				if let error {
					continuation.resume(throwing: error)
					return
				}
				guard let url else {
					continuation.resume(throwing: LoadFailure())
					return
				}
				do {
					let data = try Data(contentsOf: url)
					continuation.resume(
						returning: (url.lastPathComponent, data)
					)
				} catch {
					continuation.resume(throwing: error)
				}
			}
		}
	}
}
