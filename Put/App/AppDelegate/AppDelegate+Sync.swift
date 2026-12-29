import Foundation

extension AppDelegate {
    static func makeSyncModel(
        store: any PutStore,
        onRemoteChange: @escaping () -> Void
    ) -> SyncSettingsModel {
        let controller = SyncProjectionController(store: store) {
            let url = try projectionStoreURL()
            return try SwiftDataProjectionTransport(
                configuration: PutStoreConfiguration.projection(
                    url: url,
                    cloudKitEnabled: true
                )
            )
        }
        return SyncSettingsModel(
            store: store,
            controller: controller,
            accountChecker: SystemCloudAccountChecker(),
            onRemoteChange: onRemoteChange
        )
    }

    private static func projectionStoreURL() throws -> URL {
        let fileManager = FileManager.default
        let baseURL = try fileManager.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        let directory = baseURL.appendingPathComponent("Put", isDirectory: true)
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory.appendingPathComponent("PutProjection.store")
    }
}
