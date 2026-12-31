#if DEBUG
import SwiftUI

/// Isolated dependencies for interactive Settings previews.
@MainActor
enum SettingsPreview {
    static func store() -> SwiftDataPutStore {
        do {
            return try SwiftDataPutStore(
                configuration: PutStoreConfiguration.canonical(inMemory: true)
            )
        } catch {
            fatalError("Unable to create the Settings preview store: \(error)")
        }
    }

    static func general(store: (any PutStore)? = nil) -> GeneralSettingsModel {
        GeneralSettingsModel(store: store ?? self.store(), launchAtLoginService: PreviewLoginService())
    }

    static func shortcuts(store: (any PutStore)? = nil) -> ShortcutsSettingsModel {
        ShortcutsSettingsModel(store: store ?? self.store(), registrar: PreviewHotKeyRegistrar(), onHotKeyAction: { _ in })
    }

    static func rules(store: (any PutStore)? = nil) -> CaptureRulesModel {
        CaptureRulesModel(store: store ?? self.store())
    }

    static func sync(store: (any PutStore)? = nil) -> SyncSettingsModel {
        let store = store ?? self.store()
        let controller = SyncProjectionController(store: store) {
            throw PreviewError.unavailable
        }
        return SyncSettingsModel(
            store: store,
            controller: controller,
            accountChecker: PreviewCloudAccountChecker()
        )
    }

    static func mcp(store: (any PutStore)? = nil) -> MCPSettingsModel {
        MCPSettingsModel(store: store ?? self.store(), listener: PreviewMCPListener(), tokenGenerator: { "preview-token" })
    }

    static func scene() -> SettingsSceneModel {
        let store = store()
        let model = SettingsSceneModel()
        #if PUT_SPARKLE_SUPPORTED
            model.content = SettingsSceneContent(
                generalModel: general(store: store),
                shortcutsModel: shortcuts(store: store),
                rulesModel: rules(store: store),
                syncModel: sync(store: store),
                mcpModel: mcp(store: store),
                updateController: UpdateController(unavailableReason: "Preview updates")
            )
        #else
            model.content = SettingsSceneContent(
                generalModel: general(store: store),
                shortcutsModel: shortcuts(store: store),
                rulesModel: rules(store: store),
                syncModel: sync(store: store),
                mcpModel: mcp(store: store)
            )
        #endif
        return model
    }

    private enum PreviewError: Error {
        case unavailable
    }
}

private final class PreviewLoginService: LaunchAtLoginServicing {
    var isEnabled = false

    func setEnabled(_ enabled: Bool) throws {
        isEnabled = enabled
    }
}

private final class PreviewHotKeyRegistrar: HotKeyRegistering {
    func register(binding: HotKeyBinding, id: UInt32, action: @escaping () -> Void) -> Bool {
        true
    }

    func unregister(id: UInt32) {}
}

private struct PreviewCloudAccountChecker: CloudAccountChecking {
    func checkAvailability() async -> CloudAccountAvailability {
        .unavailable
    }
}

@MainActor
private final class PreviewMCPListener: MCPListening {
    func start(
        port: UInt16,
        onRequest: @escaping @MainActor (MCPHTTPRequest) async -> MCPHTTPResponse
    ) async throws -> UInt16 {
        port
    }

    func stop() {}
}
#endif
