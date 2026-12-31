import Foundation
import Testing

@testable import Put

struct MCPEntitlementsTests {
    private static var repositoryRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    @Test func entitlementsAllowLoopbackServerAndClientInSandboxedBuild() throws {
        let data = try Data(
            contentsOf: Self.repositoryRoot.appendingPathComponent("Config/Put.entitlements")
        )
        let plist = try #require(
            try PropertyListSerialization.propertyList(from: data, format: nil)
                as? [String: Any]
        )
        #expect(plist["com.apple.security.network.server"] as? Bool == true)
        #expect(plist["com.apple.security.network.client"] as? Bool == true)
    }

    @Test func settingsTabIncludesMCPWithNetworkSymbol() {
        #expect(SettingsTab.allCases.contains(.mcp))
        #expect(SettingsTab.mcp.title == "MCP")
        #expect(SettingsTab.mcp.symbolName == "network")
        #expect(
            SettingsTab.allCases.map(\.title) == [
                "General", "Shortcuts", "Rules", "Sync", "MCP", "Updates",
            ])
        #expect(SettingsTab.updates.title == "Updates")
        #expect(!SettingsTab.updates.symbolName.isEmpty)
    }
}
