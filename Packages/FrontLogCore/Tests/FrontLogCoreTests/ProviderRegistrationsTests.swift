import Foundation
import Testing
@testable import FrontLogCore

@Suite struct ProviderRegistrationsTests {
	@Test func githubRegistrationIsWellFormed() {
		#expect(ProviderRegistrations.githubClientID.hasPrefix("Iv"))
		#expect(ProviderRegistrations.githubDeviceCodeURL.host == "github.com")
		#expect(ProviderRegistrations.githubTokenURL.path == "/login/oauth/access_token")
	}
}
