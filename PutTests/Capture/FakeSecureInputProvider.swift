import Foundation

@testable import Put

final class FakeSecureInputProvider: SecureInputProviding {
	var isSecureInputEnabled = false
}
