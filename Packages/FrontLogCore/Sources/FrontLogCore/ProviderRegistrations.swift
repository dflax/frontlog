import Foundation

/// Public identifiers for Front Log's registered provider applications.
/// Client IDs are public by design (device flow and PKCE use no client secret), so they ship in source.
public enum ProviderRegistrations {
	/// GitHub App "Frontlog", with device flow and expiring user tokens enabled.
	public static let githubClientID = "Iv23limev9uAK70ZZ2ZH"
	public static let githubDeviceCodeURL = URL(string: "https://github.com/login/device/code")!
	public static let githubTokenURL = URL(string: "https://github.com/login/oauth/access_token")!
}
