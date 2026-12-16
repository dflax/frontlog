import Foundation

/// Public identifiers for Front Log's registered provider applications.
/// Client IDs are public by design (device flow and PKCE use no client secret), so they ship in source.
public enum ProviderRegistrations {
	/// GitHub app "Frontlog" with device flow enabled. Swapping in an OAuth App's client ID needs no code change:
	/// the `repo` scope below is what gives an OAuth App access to the user's repos without any installation step.
	public static let githubClientID = "Iv23limev9uAK70ZZ2ZH"
	public static let githubDeviceCodeURL = URL(string: "https://github.com/login/device/code")!
	public static let githubScopes = "repo"
	public static let githubTokenURL = URL(string: "https://github.com/login/oauth/access_token")!

	/// GitLab.com application "Front Log": public client, PKCE, redirect `frontlog://oauth/gitlab`.
	public static let gitlabClientID = "66f2ebf2a08c4effe429a95b2b2db2e009d7bba27db4f81c069fe35ab2142af9"
	public static let gitlabRedirectURI = "frontlog://oauth/gitlab"
	public static let gitlabScopes = "api read_user"
}
