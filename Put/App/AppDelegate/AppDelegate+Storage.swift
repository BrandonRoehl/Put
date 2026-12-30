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
        PutAppServices.makeCanonicalStore()
    }
}
