import Foundation
import Testing

@testable import Put

extension UpdateEntitlementsTests {
	@Test func productionSparkleKeysOnlyAppearInDirectReleaseSettings() throws {
		let project = try String(
			contentsOf: Self.repositoryRoot.appendingPathComponent(
				"Put.xcodeproj/project.xcproj"
			),
			encoding: .utf8
		)
		let direct = try Self.targetBlock(named: "Put", in: project)
		#expect(direct.contains("\"INFOPLIST_PREPROCESS\": \"YES\""))
		#expect(
			direct.contains(
				"\"INFOPLIST_PREPROCESSOR_DEFINITIONS[config=Release]\": \"PUT_SPARKLE_SUPPORTED=1\""
			)
		)
		let debugDefinitions =
			direct.contains(
				"\"INFOPLIST_PREPROCESSOR_DEFINITIONS[config=Debug]\": \"PUT_SPARKLE_SUPPORTED=1 DEBUG=1\""
			)
			|| direct.contains(
				"\"INFOPLIST_PREPROCESSOR_DEFINITIONS[config=Debug]\": [\n          \"PUT_SPARKLE_SUPPORTED=1\",\n          \"DEBUG=1\","
			)
		#expect(debugDefinitions)
		#expect(!direct.contains("INFOPLIST_KEY_SU"))
		#expect(direct.contains("Validate Sparkle Release Configuration"))

		let sharedPlist = try String(
			contentsOf: Self.repositoryRoot.appendingPathComponent(
				"Config/Put-Info.plist"
			),
			encoding: .utf8
		)
		let xcconfig = try String(
			contentsOf: Self.repositoryRoot.appendingPathComponent(
				"Config/Put.xcconfig"
			),
			encoding: .utf8
		)
		#expect(
			xcconfig.contains(
				"SPARKLE_PUBLIC_ED_KEY[config=Release] = RDdb6jKivR41mPdtxGpjJ2EjoVSOXiLP/g+OJyIlNj4="
			)
		)
		#expect(
			xcconfig.contains(
				"SPARKLE_PUBLIC_ED_KEY[config=Debug] = svAuDucTtMvGthE3p3pum5P0FS4E4v7I6XXxBHVXu98="
			)
		)
		#expect(sharedPlist.contains("UTExportedTypeDeclarations"))
		#expect(sharedPlist.contains("#ifdef PUT_SPARKLE_SUPPORTED"))
		#expect(
			sharedPlist.contains(
				"https:&#47;&#47;brandonroehl.github.io/Put/appcast.xml"
			)
		)
		#expect(
			sharedPlist.contains("<string>$(SPARKLE_PUBLIC_ED_KEY)</string>")
		)
		#expect(
			sharedPlist.components(separatedBy: "<key>SUPublicEDKey</key>")
				.count == 2
		)
		#expect(
			!sharedPlist.contains(
				"RDdb6jKivR41mPdtxGpjJ2EjoVSOXiLP/g+OJyIlNj4="
			)
		)
		#expect(sharedPlist.contains("SUVerifyUpdateBeforeExtraction"))
		#expect(sharedPlist.contains("SURequireSignedFeed"))
		#expect(sharedPlist.contains("SURequireFeedBundleIdentifier"))
		#expect(sharedPlist.contains("#ifdef DEBUG"))
		#expect(sharedPlist.contains("SUDefaultsDomain"))
		#expect(sharedPlist.contains("<key>SUScheduledCheckInterval</key>"))
		#expect(sharedPlist.contains("<integer>86400</integer>"))
		#expect(
			sharedPlist.contains("<key>SUScheduledImpatientCheckInterval</key>")
		)
		#expect(sharedPlist.contains("<integer>2678400</integer>"))
		#expect(sharedPlist.contains("<key>SUAutomaticallyUpdate</key>"))

		let script = try String(
			contentsOf: Self.repositoryRoot.appendingPathComponent(
				"Scripts/validate-sparkle-config.sh"
			),
			encoding: .utf8
		)
		#expect(script.contains("-DPUT_SPARKLE_SUPPORTED=1"))
		#expect(script.contains("SPARKLE_PUBLIC_ED_KEY[config=Release]"))
		#expect(script.contains("Config/Put.xcconfig"))
		#expect(
			!script.contains("RDdb6jKivR41mPdtxGpjJ2EjoVSOXiLP/g+OJyIlNj4=")
		)
	}
}
