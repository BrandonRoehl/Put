import Testing

@testable import Put

struct BuildFlagTests {
    @Test func parsesEnabledValues() {
        #expect(BuildFlag(rawValue: "YES").isEnabled)
        #expect(BuildFlag(rawValue: " yes ").isEnabled)
        #expect(BuildFlag(rawValue: "TRUE").isEnabled)
        #expect(BuildFlag(rawValue: "1").isEnabled)
    }

    @Test func parsesDisabledAndUnknownValues() {
        #expect(!BuildFlag(rawValue: "NO").isEnabled)
        #expect(!BuildFlag(rawValue: "false").isEnabled)
        #expect(!BuildFlag(rawValue: "0").isEnabled)
        #expect(!BuildFlag(rawValue: "").isEnabled)
        #expect(!BuildFlag(rawValue: "unexpected").isEnabled)
    }
}

struct BuildCapabilitiesTests {
    @Test func directBuildHonorsDirectPasteFlag() {
        let enabled = BuildCapabilities.resolved(
            distribution: .direct,
            directPasteFlag: .yes
        )
        #expect(enabled.directPasteSupported)

        let disabled = BuildCapabilities.resolved(
            distribution: .direct,
            directPasteFlag: .no
        )
        #expect(!disabled.directPasteSupported)
    }

    @Test func macAppStoreForcesDirectPasteOffRegardlessOfFlag() {
        let enabled = BuildCapabilities.resolved(
            distribution: .macAppStore,
            directPasteFlag: .yes
        )
        #expect(!enabled.directPasteSupported)
        #expect(enabled.distribution == .macAppStore)

        let disabled = BuildCapabilities.resolved(
            distribution: .macAppStore,
            directPasteFlag: .no
        )
        #expect(!disabled.directPasteSupported)
    }
}

struct DirectPasteGateTests {
    @Test func unsupportedBuildNeverAllowsDirectPaste() {
        let gate = DirectPasteGate(isSupported: false)
        #expect(!gate.allowsDirectPaste(whenEnabled: true))
        #expect(!gate.allowsDirectPaste(whenEnabled: false))
    }

    @Test func supportedBuildRequiresEnabledToggle() {
        let gate = DirectPasteGate(isSupported: true)
        #expect(gate.allowsDirectPaste(whenEnabled: true))
        #expect(!gate.allowsDirectPaste(whenEnabled: false))
    }

    @Test func runtimeSupportMatchesGate() {
        #expect(DirectPasteSupport.gate.isSupported == DirectPasteSupport.isSupported)
    }
}
