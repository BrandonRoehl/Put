import Foundation
import Testing
@testable import Put

struct SyncEntitlementsTests {
    private static var repositoryRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    @Test func cloudKitEntitlementRequiresCloudKitServiceAndContainer() {
        let container = PutStoreConfiguration.cloudKitContainerIdentifier
        #expect(
            CloudKitEntitlements.hasCloudKitAccess(
                services: ["CloudKit"],
                containers: [container],
                containerIdentifier: container
            )
        )
        #expect(
            !CloudKitEntitlements.hasCloudKitAccess(
                services: ["CloudKit"],
                containers: [],
                containerIdentifier: container
            )
        )
        #expect(
            !CloudKitEntitlements.hasCloudKitAccess(
                services: [],
                containers: [container],
                containerIdentifier: container
            )
        )
        #expect(
            !CloudKitEntitlements.hasCloudKitAccess(
                services: ["CloudKit"],
                containers: ["iCloud.com.example.Other"],
                containerIdentifier: container
            )
        )
        #expect(
            !CloudKitEntitlements.hasCloudKitAccess(
                services: nil,
                containers: nil,
                containerIdentifier: container
            )
        )
    }

    @Test func entitlementsFileConfiguresCloudKitAndNetworkForAllTargets() throws {
        let root = Self.repositoryRoot
        let entitlementsURL = root.appendingPathComponent("Config/Put.entitlements")
        let data = try Data(contentsOf: entitlementsURL)
        let plist = try #require(
            try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        )
        let services = try #require(plist["com.apple.developer.icloud-services"] as? [String])
        #expect(services.contains("CloudKit"))
        let containers = try #require(
            plist["com.apple.developer.icloud-container-identifiers"] as? [String]
        )
        #expect(containers.contains(PutStoreConfiguration.cloudKitContainerIdentifier))
        #expect(plist["com.apple.security.network.client"] as? Bool == true)

        let project = try String(
            contentsOf: root.appendingPathComponent("Put.xcodeproj/project.xcproj"),
            encoding: .utf8
        )
        let occurrences =
            project.components(
                separatedBy: "\"CODE_SIGN_ENTITLEMENTS\": \"Config/Put.entitlements\""
            ).count - 1
        #expect(occurrences == 3)
        #expect(project.contains("\"path\": \"Put.entitlements\""))
        for name in ["\"name\": \"Put\"", "\"name\": \"Put Copy-Only\"", "\"name\": \"Put MAS\""] {
            #expect(project.contains(name))
        }
    }
}
