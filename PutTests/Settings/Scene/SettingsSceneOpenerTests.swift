import Testing

@testable import Put

struct SettingsSceneOpenerTests {
    @Test func resolvesOpenSettingsAction() {
        #expect(SettingsSceneOpener().isReady)
    }
}
