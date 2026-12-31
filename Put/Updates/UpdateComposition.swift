#if PUT_SPARKLE_SUPPORTED
import Foundation

/// Builds the single retained update controller from the resolved startup configuration.
enum UpdateComposition {
    static func makeController(
        bundle: Bundle = .main,
        environment: [String: String] = ProcessInfo.processInfo.environment,
        isDebugBuild: Bool = UpdateBuild.isDebug,
        isHostedTest: Bool = UpdateBuild.isHostedTest()
    ) -> UpdateController {
        let decision = UpdateStartupResolver.resolve(
            bundle: bundle,
            environment: environment,
            isDebugBuild: isDebugBuild,
            isHostedTest: isHostedTest
        )
        switch decision {
        case .inactive(let reason):
            return UpdateController(unavailableReason: reason)
        case .active(.applicationInfoPlist):
            return UpdateController(
                adapter: SparkleUpdaterAdapter(),
                notificationService: isHostedTest ? nil : SystemUpdateNotificationService()
            )
        case .active(.testFeed(let url)):
            return UpdateController(
                adapter: SparkleUpdaterAdapter(testFeedURL: url),
                notificationService: isHostedTest ? nil : SystemUpdateNotificationService()
            )
        }
    }
}
#endif
