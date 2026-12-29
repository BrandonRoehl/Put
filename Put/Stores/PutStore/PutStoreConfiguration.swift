import Foundation
import SwiftData

/// Store configurations. The canonical store always disables CloudKit.
enum PutStoreConfiguration {
    static let cloudKitContainerIdentifier = "iCloud.com.brandonroehl.Put"

    static func canonical(url: URL? = nil, inMemory: Bool = false) -> ModelConfiguration {
        if let url {
            return ModelConfiguration(
                "PutLocal",
                schema: CanonicalSchema.schema,
                url: url,
                cloudKitDatabase: .none
            )
        }
        return ModelConfiguration(
            "PutLocal",
            schema: CanonicalSchema.schema,
            isStoredInMemoryOnly: inMemory,
            cloudKitDatabase: .none
        )
    }

    static func projection(
        url: URL? = nil,
        inMemory: Bool = false,
        cloudKitEnabled: Bool = true
    ) -> ModelConfiguration {
        let usesCloudKit = cloudKitEnabled && !inMemory
        let database: ModelConfiguration.CloudKitDatabase = usesCloudKit ? .automatic : .none
        if let url {
            return ModelConfiguration(
                "PutProjection",
                schema: ProjectionSchema.schema,
                url: url,
                cloudKitDatabase: database
            )
        }
        return ModelConfiguration(
            "PutProjection",
            schema: ProjectionSchema.schema,
            isStoredInMemoryOnly: inMemory || !cloudKitEnabled,
            cloudKitDatabase: database
        )
    }
}
