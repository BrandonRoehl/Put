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

    private static func targetBlock(named name: String, in project: String) throws -> String {
        let marker = "\"name\": \"\(name)\",\n      \"id\": \""
        let start = try #require(project.range(of: marker)?.lowerBound)
        let remainder = project[start...]
        if let end = remainder.range(of: "\n    }, {")?.lowerBound {
            return String(remainder[..<end])
        }
        return String(remainder)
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

    @Test func entitlementsFileConfiguresCloudKitNetworkAndPushForBothTargets() throws {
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
        #expect(plist["com.apple.security.network.server"] as? Bool == true)
        #expect(plist["com.apple.developer.aps-environment"] as? String == "development")
    }

    @Test func projectShipsOnlyDirectAndMacAppStoreTargets() throws {
        let root = Self.repositoryRoot
        let project = try String(
            contentsOf: root.appendingPathComponent("Put.xcodeproj/project.xcproj"),
            encoding: .utf8
        )
        let occurrences =
            project.components(
                separatedBy: "\"CODE_SIGN_ENTITLEMENTS\": \"Config/Put.entitlements\""
            ).count - 1
        #expect(occurrences == 2)
        #expect(project.contains("\"path\": \"Put.entitlements\""))
        #expect(project.contains("\"target-membership\": [ \"Put\", \"Put MAS\" ]"))
        for name in ["\"name\": \"Put\"", "\"name\": \"Put MAS\""] {
            #expect(project.contains(name))
        }
        #expect(!project.contains("Put Copy-Only"))
        #expect(!project.contains("000000000000000100000001"))
        #expect(project.contains("\"name\": \"PutTests\""))
        #expect(project.contains("\"name\": \"PutUITests\""))
        #expect(project.contains("\"id\": \"000000000000000100000000\""))
        #expect(project.contains("\"id\": \"000000000000000100000002\""))

        let direct = try Self.targetBlock(named: "Put", in: project)
        #expect(direct.contains("\"ENABLE_APP_SANDBOX\": \"NO\""))
        #expect(direct.contains("\"ENABLE_HARDENED_RUNTIME\": \"YES\""))
        #expect(direct.contains("\"PUT_DIRECT_PASTE_SUPPORTED\": \"YES\""))
        #expect(
            direct.contains(
                "\"SWIFT_ACTIVE_COMPILATION_CONDITIONS[config=Debug]\": \"$(inherited) DEBUG PUT_DIRECT_PASTE_SUPPORTED PUT_SPARKLE_SUPPORTED\""
            )
        )
        #expect(
            direct.contains(
                "\"SWIFT_ACTIVE_COMPILATION_CONDITIONS[config=Release]\": \"$(inherited) PUT_DIRECT_PASTE_SUPPORTED PUT_SPARKLE_SUPPORTED\""
            )
        )

        let macAppStore = try Self.targetBlock(named: "Put MAS", in: project)
        #expect(macAppStore.contains("\"ENABLE_APP_SANDBOX\": \"YES\""))
        #expect(macAppStore.contains("\"ENABLE_HARDENED_RUNTIME\": \"YES\""))
        #expect(macAppStore.contains("\"PUT_DIRECT_PASTE_SUPPORTED\": \"NO\""))
        #expect(!macAppStore.contains("SWIFT_ACTIVE_COMPILATION_CONDITIONS"))
        #expect(!macAppStore.contains("PUT_SPARKLE_SUPPORTED"))

        let schemes = try FileManager.default.contentsOfDirectory(
            atPath: root.appendingPathComponent("Put.xcodeproj/xcshareddata/xcschemes").path
        )
        #expect(Set(schemes) == ["Put.xcscheme", "Put MAS.xcscheme"])
    }
}
