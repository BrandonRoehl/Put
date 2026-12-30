import Foundation

nonisolated enum MCPSettingKeys {
    static let enabled = "mcp.enabled"
    static let port = "mcp.port"
    static let token = "mcp.token"
}

nonisolated enum MCPServerDefaults {
    static let port = 38_917
    static let minPort = 1024
    static let maxPort = 65_535
}

nonisolated enum MCPPortRules {
    static func isValid(_ port: Int) -> Bool {
        port >= MCPServerDefaults.minPort && port <= MCPServerDefaults.maxPort
    }
}

extension PutStore {
    /// Device-local MCP enable preference; defaults OFF and is never projected.
    func mcpEnabled() throws -> Bool {
        guard let raw = try setting(forKey: MCPSettingKeys.enabled) else { return false }
        switch raw.lowercased() {
        case "true", "1", "yes":
            return true
        case "false", "0", "no":
            return false
        default:
            return false
        }
    }

    func setMCPEnabled(_ enabled: Bool) throws {
        try setSetting(enabled ? "true" : "false", forKey: MCPSettingKeys.enabled)
    }

    /// Device-local MCP loopback port; invalid stored values fall back to the default.
    func mcpPort() throws -> Int {
        guard let raw = try setting(forKey: MCPSettingKeys.port), let port = Int(raw),
            MCPPortRules.isValid(port)
        else {
            return MCPServerDefaults.port
        }
        return port
    }

    func setMCPPort(_ port: Int) throws {
        guard MCPPortRules.isValid(port) else { return }
        try setSetting(String(port), forKey: MCPSettingKeys.port)
    }

    /// Device-local bearer token, generated on first enable and never projected.
    func mcpToken() throws -> String? {
        guard let raw = try setting(forKey: MCPSettingKeys.token), !raw.isEmpty else {
            return nil
        }
        return raw
    }

    func setMCPToken(_ token: String) throws {
        guard !token.isEmpty else { return }
        try setSetting(token, forKey: MCPSettingKeys.token)
    }
}

extension PutStore {
    /// Fallback used by test doubles that do not override the SwiftData query.
    func registerCount(onPutboard boardID: UUID) throws -> Int {
        try registers().reduce(0) { count, register in
            count + (register.putboardID == boardID ? 1 : 0)
        }
    }

    /// Fallback used by test doubles that do not override the SwiftData query.
    func registerMatches(
        inPutboardIDs boardIDs: Set<UUID>,
        matching query: String?,
        kind: RegisterKind?
    ) throws -> [RegisterSnapshot] {
        guard !boardIDs.isEmpty else { return [] }
        let ordered = try registers().sorted {
            StorageSnapshotSorting.registers($0, $1)
        }
        return ordered.filter { register in
            guard let boardID = register.putboardID, boardIDs.contains(boardID) else {
                return false
            }
            if let kind, register.kind != kind { return false }
            guard let query, !query.isEmpty else { return true }
            return register.matchesSearch(query)
        }
    }

    /// Fallback used by test doubles that do not override the SwiftData query.
    func registerSearchSnapshots(
        inPutboardIDs boardIDs: Set<UUID>,
        matching query: String,
        kind: RegisterKind?,
        limit: Int
    ) throws -> [RegisterSnapshot] {
        guard limit > 0 else { return [] }
        let matches = try registerMatches(
            inPutboardIDs: boardIDs,
            matching: query,
            kind: kind
        )
        return Array(matches.prefix(limit))
    }
}
