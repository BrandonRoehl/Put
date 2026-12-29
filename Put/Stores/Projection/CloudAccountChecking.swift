import Foundation
#if canImport(CloudKit)
    import CloudKit
#endif
#if canImport(Security)
    import Security
#endif

enum CloudAccountAvailability: Equatable, Sendable {
    case available
    case noAccount
    case unavailable
    case error
    case missingEntitlement

    static var signedOut: Self { .noAccount }
}

protocol CloudAccountChecking {
    func checkAvailability() async -> CloudAccountAvailability
}

/// Reads the current process's CloudKit code-signing entitlements.
enum CloudKitEntitlements {
    static let servicesKey = "com.apple.developer.icloud-services"
    static let containersKey = "com.apple.developer.icloud-container-identifiers"

    static func hasCloudKitAccess(
        services: Any?,
        containers: Any?,
        containerIdentifier: String
    ) -> Bool {
        guard let services = services as? [String],
            services.contains("CloudKit"),
            let containers = containers as? [String],
            containers.contains(containerIdentifier)
        else {
            return false
        }
        return true
    }

    static func current(containerIdentifier: String) -> Bool {
        #if canImport(Security)
            guard let task = SecTaskCreateFromSelf(nil) else { return false }
            let services = SecTaskCopyValueForEntitlement(
                task,
                servicesKey as CFString,
                nil
            )
            let containers = SecTaskCopyValueForEntitlement(
                task,
                containersKey as CFString,
                nil
            )
            return hasCloudKitAccess(
                services: services,
                containers: containers,
                containerIdentifier: containerIdentifier
            )
        #else
            return false
        #endif
    }
}

/// Real iCloud account check isolated behind CloudKit availability.
struct SystemCloudAccountChecker: CloudAccountChecking {
    let containerIdentifier: String
    private let hasCloudKitEntitlement: () -> Bool

    init(
        containerIdentifier: String = PutStoreConfiguration.cloudKitContainerIdentifier
    ) {
        self.containerIdentifier = containerIdentifier
        self.hasCloudKitEntitlement = {
            CloudKitEntitlements.current(containerIdentifier: containerIdentifier)
        }
    }

    init(
        containerIdentifier: String = PutStoreConfiguration.cloudKitContainerIdentifier,
        hasCloudKitEntitlement: @escaping () -> Bool
    ) {
        self.containerIdentifier = containerIdentifier
        self.hasCloudKitEntitlement = hasCloudKitEntitlement
    }

    func checkAvailability() async -> CloudAccountAvailability {
        // CloudKit requires signed-in entitlements; probing without them logs a
        // CloudKit entitlement failure instead of returning a useful status.
        guard hasCloudKitEntitlement() else {
            return .missingEntitlement
        }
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
