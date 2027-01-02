#if PUT_SPARKLE_SUPPORTED
	import Foundation

	/// Build and launch facts used to keep production updates isolated from tests and development builds.
	enum UpdateBuild {
		static var isDebug: Bool {
			#if DEBUG
				true
			#else
				false
			#endif
		}

		static func isHostedTest(processInfo: ProcessInfo = .processInfo)
			-> Bool
		{
			let environment = processInfo.environment
			if environment["XCTestConfigurationFilePath"] != nil
				|| environment["XCTestBundlePath"] != nil
			{
				return true
			}
			return NSClassFromString("XCTestCase") != nil
		}
	}
#endif
