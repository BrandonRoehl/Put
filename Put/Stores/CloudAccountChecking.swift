import Foundation
#if canImport(CloudKit)
    import CloudKit
#endif

enum CloudAccountAvailability: Equatable, Sendable {
    case available
    case noAccount
    case unavailable
    case error

    static var signedOut: Self { .noAccount }
}

@MainActor
protocol CloudAccountChecking {
    func checkAvailability() async -> CloudAccountAvailability
}

/// Real iCloud account check isolated behind CloudKit availability.
@MainActor
struct SystemCloudAccountChecker: CloudAccountChecking {
    let containerIdentifier: String

    init(
        containerIdentifier: String = PutStoreConfiguration.cloudKitContainerIdentifier
    ) {
        self.containerIdentifier = containerIdentifier
    }

    func checkAvailability() async -> CloudAccountAvailability {
        #if canImport(CloudKit)
            let container = CKContainer(identifier: containerIdentifier)
            do {
                let status = try await container.accountStatus()
                switch status {
                case .available:
                    return .available
                case .noAccount:
                    return .noAccount
                case .restricted, .temporarilyUnavailable:
                    return .unavailable
                case .couldNotDetermine:
                    return .error
                @unknown default:
                    return .error
                }
            } catch {
                return .error
            }
        #else
            return .unavailable
        #endif
    }
}
