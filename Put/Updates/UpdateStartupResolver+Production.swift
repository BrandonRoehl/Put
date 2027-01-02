#if PUT_SPARKLE_SUPPORTED
	import Foundation

	extension UpdateStartupResolver {
		static func resolveProduction(bundle: Bundle)
			-> UpdateStartupDecision
		{
			guard let feed = stringValue("SUFeedURL", in: bundle),
				feed == productionFeedString,
				let url = URL(string: feed),
				url.scheme?.lowercased() == "https"
			else {
				return .inactive(
					reason: "Production update feed URL is missing or invalid."
				)
			}
			guard let key = stringValue("SUPublicEDKey", in: bundle),
				isValidEd25519PublicKey(key)
			else {
				return .inactive(
					reason:
						"Production Sparkle public key is missing or invalid."
				)
			}
			guard
				boolValue("SUVerifyUpdateBeforeExtraction", in: bundle) == true,
				boolValue("SURequireSignedFeed", in: bundle) == true,
				boolValue("SURequireFeedBundleIdentifier", in: bundle) == true
			else {
				return .inactive(
					reason:
						"Production Sparkle security settings are incomplete."
				)
			}
			guard boolValue("SUEnableSystemProfiling", in: bundle) != true,
				boolValue("SUAllowsPackageUpdates", in: bundle) != true
			else {
				return .inactive(
					reason:
						"Production Sparkle profiling and package updates must stay off."
				)
			}
			return .active(.applicationInfoPlist)
		}

		private static func boolValue(_ key: String, in bundle: Bundle) -> Bool?
		{
			guard let raw = bundle.object(forInfoDictionaryKey: key) else {
				return nil
			}
			if let string = raw as? String {
				switch string.trimmingCharacters(in: .whitespacesAndNewlines)
					.uppercased()
				{
				case "YES", "TRUE", "1":
					return true
				case "NO", "FALSE", "0":
					return false
				default:
					return nil
				}
			}
			if let number = raw as? NSNumber {
				return number.boolValue
			}
			return nil
		}
	}
#endif
