import Foundation
import Testing
@testable import FrontLogCore

@Suite struct ProviderRegistrationsTests {
	@Test func githubRegistrationIsWellFormed() {
		#expect(ProviderRegistrations.githubClientID.hasPrefix("Iv"))
		#expect(ProviderRegistrations.githubDeviceCodeURL.host == "github.com")
		#expect(ProviderRegistrations.githubTokenURL.path == "/login/oauth/access_token")
	}

	@Test func gitlabRegistrationIsWellFormed() {
		#expect(ProviderRegistrations.gitlabClientID.count == 64)
		#expect(URL(string: ProviderRegistrations.gitlabRedirectURI)?.scheme == "frontlog")
		#expect(ProviderRegistrations.gitlabScopes.contains("api"))
	}
}
