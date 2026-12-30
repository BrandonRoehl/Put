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

    static func imageExportsRoot() -> URL {
        PutAppServices.makeImageExportsRoot()
    }

    static func makeCanonicalStore(
        imageExportMaintenance: (any ImageExportMaintaining)? = nil
    ) -> SwiftDataPutStore {
        PutAppServices.makeCanonicalStore(
            imageExportMaintenance: imageExportMaintenance
        )
    }
}
