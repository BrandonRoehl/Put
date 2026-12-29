import Foundation

extension AppDelegate {
    static func managedFilesRoot() -> URL {
        let base =
            (try? FileManager.default.url(
                for: .applicationSupportDirectory,
                in: .userDomainMask,
                appropriateFor: nil,
                create: true
            )) ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("Put/ManagedFiles", isDirectory: true)
    }

    static func makeCanonicalStore() -> SwiftDataPutStore {
        do {
            let fileManager = FileManager.default
            let baseURL = try fileManager.url(
                for: .applicationSupportDirectory,
                in: .userDomainMask,
                appropriateFor: nil,
                create: true
            )
            let directory = baseURL.appendingPathComponent("Put", isDirectory: true)
            try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
            let storeURL = directory.appendingPathComponent("PutLocal.store")
            return try SwiftDataPutStore(
                configuration: PutStoreConfiguration.canonical(url: storeURL)
            )
        } catch {
            NSLog("Put: failed to open persistent store, using in-memory store: \(error)")
            do {
                return try SwiftDataPutStore(
                    configuration: PutStoreConfiguration.canonical(inMemory: true)
                )
            } catch {
                fatalError("Put could not create an in-memory canonical store: \(error)")
            }
        }
    }
}
